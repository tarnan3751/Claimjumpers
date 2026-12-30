# HUD

`src/game/hud.gd`: the on-screen UI, a `CanvasLayer` built in code. It reads `BaseState` for
display and reports presses as signals; it never changes game state. `main.gd` wires the
signals to `PlacementController` (`input-camera.md`). Two controls of its own draw in code:
`HudIcon` (`hud_icon.gd`), the vector icons and the emblems' pictures, and `DroneRing`
(`drone_ring.gd`), the drones.
`InkBox` (`ink_box.gd`), a `StyleBox`, is the shape every button, panel, trough and chip takes
from the theme (**Shapes**). `ModelPreview` (`model_preview.gd`), a node under it, renders the cards'
pictures, the buildings' and the units'. The battle's attack HUD, `BattleHud` (`battle_hud.gd`), is a `CanvasLayer` of its
own in the same theme (**Battle HUD**).
`SystemMap` (`system_map.gd`), the raid selection screen, is a screen the HUD hosts over a 3D scene
of its own (**System map**), built on three parts a second screen can reuse: the raid targets (`raid_target.gd`,
`raid_targets.gd`), the target sheet (`target_sheet.gd`) and the outpost layouts (`outpost_layouts.gd`).
`BattleLog` (`battle_log.gd`), the battles kept and their replays, is a docked panel of its own that shows
plain rows (`BattleLogRow`, `battle_log_row.gd`; **Battle log**).

## The touch rule

`WorldInput` uses `_unhandled_input`, so any `Control` that is not `MOUSE_FILTER_IGNORE`
swallows every touch over it and the world underneath stops responding. Layout-only containers
that span empty screen space — the root, the top bar's column and its rows, the place bar's
row, the build panel's rows, the army panel's rows and columns — are set to `MOUSE_FILTER_IGNORE`. Panels and buttons keep the
default and block, which is what they should do. A new container must be IGNORE unless it is
meant to block. The meters and the drone meter block too, like the panels: an opaque part of the
HUD never lets a tap through to select or drag what lies under it. Each meter's root and the
drone meter are `MOUSE_FILTER_STOP`, and a meter's own parts (trough, fill, amount, icon) are IGNORE,
so the root is what a touch lands on; the gaps between the meters pass a touch to the world. The
toast is IGNORE, so it never blocks the world while it shows. The Expedition button's starburst is
IGNORE, so a touch on it presses the button, and so are the Train button's, its mark and a locked
Train tab's padlock. The system map's root, its labels and its layout
containers are IGNORE, so a touch on its empty space reaches its scene's own `WorldInput`; its
buttons, its title's slab, its hint and its sheet's panel stop theirs (**System map**).

The build cards are the one exception: they are `MOUSE_FILTER_PASS`, so a drag that starts on
a card also reaches the `ScrollContainer` and scrolls the strip (with the default `STOP` it
does not). The build panel's `PanelContainer` behind them is `STOP`, so a touch anywhere on the
open panel never reaches the world. Each card's content (its drawn parts, its picture, its labels and
their rows) is IGNORE, so the button itself is what a touch lands on, and so is the strip's fade over
the cards' row (`StripFade`). The army
panel's cards are the same build cards, on a `STOP` panel. Its queue column's entries are paper
cards that take no touch, so a drag on one reaches the column's `ScrollContainer`; only their cancel
buttons (`STOP`) take a tap. The Battle log is a `STOP` panel too: its cards take no touch, so a drag
scrolls their strip, and its Replay and Revenge buttons are `PASS`, as the build cards are; so are the rows of the
alliance's lists that open something.

## Theme

The look is style B, **Ink and Action** (decided 2026-12-07, from four rendered
directions): the shapes of a comic page, slanted boxes with hard black offset shadows, a two-tone cel
band on the bright fills, halftone dots, starburst badges, paper-white cards on a dark indigo panel.
One `Theme`, built in `_make_theme`, styles every part: its fonts, sizes, colors and `InkBox`es.
Controls take their style from it by type variation (`theme_type_variation`: `BuildButton`,
`TabButton`, `MeterText` and so on), not by overrides of their own; only a shortfall's cost number
takes the shortfall red as an override, and a full meter its digits' yellow. The buttons take no
focus. The build cards, and the army panel's, take a variation per category and turn
(`card_variation`).

**Fonts** (`assets/fonts/`, Google Fonts under the SIL Open Font License, each with its
`OFL.txt`, imported with Godot's default dynamic font settings): **Bangers** for the buttons, the
tabs, the meters' digits, the toast, the build cards' names, counts and lock strips, the
Expedition burst's count and the titles; **Lilita One**, the theme's default, for every other text
(the cost numbers, the small lines), the debug row's included. The display text spreads its letters
(`_spaced`, a `FontVariation`): 2 px on the big buttons, 1 on the tabs, the toast, the meters' digits
and the cards' names.

**Type scale** (720p): nothing smaller than 17 px but the debug row's (**Layout**). Bangers: Build and
Expedition 38 (`BIG_TEXT`), the place bar's buttons 36 (`BAR_TEXT`), the tabs 27 (`TAB_TEXT`), the
meters' digits 26 (`MeterText`), the toast 25 (`ToastText`), the Expedition burst's count 24
(`BadgeText`), the cards' names 23 (`InkCardName`), their counts and lock strips 21 (`BurstText`,
`InkLockText`), titles 30 (`InfoTitle`); the info panel's name 36 (`InfoName`), its upgrade's word 34
(`UpgradeWord`), its "MAX LEVEL" 30 (`MaxLevelText`) and its level's chip 22 (`LevelText`). Lilita One:
a build card's cost 22 (`InkCardCost`), its time and strips 17 (`InkCardTime`, `InkCardStrip`); the
info panel's stats 19 (`InfoDetail`, `InfoNext`), its upgrade's cost 24, or 20 where it must
(`UpgradeCost`, `UpgradeCostSmall`), a busy building's meter's words 20 (`ProgressText`); the Battle
log's destruction, Bangers 34 (`LogFigure`), its word and a refusal's reason 17 (`LogFigureWord`,
`LogReason`), its Replay the tabs' 27 (`ReplayButton`), as the Log button's word (`LogButton`); the surfaces
the later lanes restyle keep their lines at 19 (`CardCount` and `CardReason`, `HousingText`), and the
close buttons' (unused) text 28; the system map's sizes are under **System map**. The army panel: the queue's heading and count, Bangers 27
(`QueueHeading`, `QueueCount`), the head's name, Bangers 24 (`QueueHeadName`), a waiting entry's
name, 19 (`QueueName`), the head's state, 17 (`QueueHeadTime`); its cards take the build cards'. The HUD is 720 px tall under the `canvas_items` stretch, so on a 6.1-inch
phone a pixel is about 0.09 mm: 17 px is a 1.5 mm em, 22 a 2 mm one, and a 56 px button 5 mm.

Bangers has no `∞`, which the meters show under the dev cheats, so the meters' digits take a
`FontVariation` of it (`_meter_font`) whose fallback is the engine's own font, `ThemeDB.fallback_font`:
the sign draws the same on every platform rather than from whatever font the system has. Only the
meters fall back. The shared fonts have no fallback, since a fallback's taller line metrics would
space every other text, the building view's timer label included, wider.

**Palette** (constants on `Hud`):

| Role | Value | Where |
| --- | --- | --- |
| Ink `INK` | `0D0A1A` | every outline and every hard shadow, at full strength (`SHADOW` is the same), text outlines, text on paper and on the bright fills, the information toast's mark |
| Panel `PANEL` | `2B2080`, opaque | the build panel, the army panel, the info panel, the place bar, the settings; busy drone slots |
| Paper `PAPER` | `FFFDF3` | the build cards, unselected tabs, secondary buttons (Cancel, the info panel's Move, the Log button), the gear, the Battle log's cards, a replay's plate, the close buttons' cross, the info panel's level and "MAX LEVEL" chips |
| Trough `TROUGH` | `1A124F` | the meters' troughs, the info panel's stats' bars, a refused upgrade button |
| Stat green `STAT_FILL` | `6FE06A` | the one fill of the info panel's stats' bars (the mock-up's green) |
| Yellow `GOLD` and its band `GOLD_BAND` | `FFE135`, `FFF48F` | commit and spend: Build, Place, the upgrade button, Attack, the battle's Return; the toast, the bursts, the lock strips, the deploy cards' and the result tiles' count chips, a full meter's digits and line, the cleared stamp, won stars, a victory's banner, the result's destruction; the info panel's name, a next level's value and its gain's stripes |
| Select cyan `ACCENT` and its band `ACCENT_BAND` | `3EDCFF`, `A8F3FF` | the selected and the safe only: the selected tab, Done, Train, Make and Research, the Train button, the Train panel's chosen chip, Scan, Keep fighting, the Battle log's Replay, free drones; Donate and the burst of the requests to donate to |
| Raid orange `RAID` and its band `RAID_BAND` | `FF4A2E`, `FF9166` | the Expedition button, a Battle log card's header block (an attack on another player's is the players' green, a defense's the shield's blue) |
| Shield blue `SHIELD` | `3E8BFF` | the player's shield (its mark), a defense's header block in the Battle log |
| Alert red `ALERT` | `FF3B5C` | the close buttons, a shortfall's strip and every other reason a build card gives, a refused Replay's reason, a refusal's toast mark; in battle End and End battle, a replay's Exit, a defeat's banner and the slab behind a victory's |
| Shortfall `SHORT` | `E3183D` | a cost number the base cannot pay |
| Text `TEXT`, dim `TEXT_DIM` | `FFFDF3`, `D5CDFA` | text on the dark panel |
| Ink dim `INK_DIM` | `57506B` | dim text on paper (a build card's time) |
| Locked `LOCKED_CARD`, `LOCKED_BLOCK`, `DARK_STRIP` | `CFCBD8`, `8B86A0`, `4A4560` | a locked build card's face, its header block and its name strip; `DARK_STRIP` also a maxed card's "Max built"; `LOCKED_CARD` a locked Train tab (`TabLocked`, its words `INK_DIM`) |
| Disabled `DISABLED_FILL` | `8B86A0` | a button that cannot be pressed now, without its band, its text at 55 % |
| Card `CARD`, `CARD_DISABLED` | `3B3670`, `2E2B55` | `CARD` no surface's since the sector map's restyle (the icon sheet's card page); `CARD_DISABLED` the debug row's chips |
| Resource colors | `rules.json`, `Catalog.resource_color`: metal `7FB2EE`, crystal `D05CFF`, antimatter `6B5BFF`, the set's own (**Icons**) | the meters' fills (the icons have their own colors) |
| Category colors `CATEGORY_STRIPE` | `MaterialKit` roles: resources `ENERGY`, army `ARMY`, defense `DEFENSE`, traps `HAZARD` | a build card's header block (its band the color 45 % toward white); a category not listed takes `ACCENT` |
| Army accent | `MaterialKit.ARMY`, `FF7F11` | the army category's color (`CATEGORY_STRIPE`): the unit cards' header blocks and tiles; the training header's housing meter's fill, the training queue's head fill |
| Nanite green | `MaterialKit.NANITE_GREEN` | the abilities' cards' header blocks and tiles (`ABILITIES`), the making queue's head fill |

**Color roles.** Gold commits a spend (Build, Place, Upgrade, Attack), raid orange starts a raid
(Expedition), cyan is the selected or the safe choice only (the selected tab, Done, Keep fighting);
each carries ink text but Expedition, whose paper label is outlined in ink. Alert red closes (every
close button) and refuses (a shortfall's strip, a refusal's mark); in battle it ends (End, End
battle, a defeat's banner), its paper text outlined in ink, so it reads as stop. Place takes
`CommitButton` and swaps to the cyan `ConfirmButton` while walls are painted, when it reads Done.

**Shapes.** Every button, panel, trough and chip is an `InkBox` (`ink_box.gd`), a `StyleBox` that
draws in its `_draw` what a `StyleBoxFlat` cannot: square corners and an ink border (`BORDER`, 4 px;
`BORDER_BIG`, 5, on the big buttons and the floating panels); a hard ink shadow with no blur, offset
down and right (`SHADOW_BIG` 8 on the big buttons, `SHADOW_CARD` 7 on the build cards, `SHADOW_TOAST`
6 on the toast and the upgrade button, `SHADOW_SMALL` 5 on the tabs, the gear, the close buttons,
the troughs and the dark cards, `SHADOW_PANEL` 10 on a floating panel); a slant like italics (CSS's
skewX: `SLANT` -8 degrees on the buttons, the gear, the toast, the strips and chips; `SLANT_TAB` -10 on
the tabs and the close buttons; `SLANT_METER` -14 on the meters' troughs and slots), with the
control's text and icons left upright, since only the box is drawn slanted; a turn about its center
(the build cards'); the cel band, a bright fill's lighter color over the left 30 % of the box, cut
on a 112-degree diagonal (`InkBox.BAND_SHARE`, `BAND_ANGLE`); on a panel, ink halftone dots (a 2.5 px
dot every 12 px at 50 %) in its top-right corner fading out along 205 degrees to nothing 58 % of the
way across (`InkBox.dots`, `corner_fade`); on a build card, its header block. A docked bottom panel
(`docked`: the build panel and the army panel) has no border and no shadow, only a 6 px ink line
along its top (`PANEL_LINE`), and the halftone. The whole box is one triangle array (`HudIcon.Pen`),
so one draw call however much it draws, and it keeps the arrays it built for each rect it is drawn
in (eight at most: a ninth rect drops the first of them it kept, whatever was drawn in since, as a
drawing in a rect it keeps does not count as newer), so a redraw (a press, a show) only hands them to the renderer again; the
halftone's dots are built once. A pressed button or card is 15 % lighter (`PRESSED_LIGHTEN`) and
moves onto its shadow (`sink`, the shadow's offset), its text with it (the content margins shift); a
card's content, which is not the button's text, sinks with it (`_card_body`, `_sink`, by the card's
shadow); the selected tab is raised 5 px with its shadow (`offset`, `TAB_LIFT`). Hover is a shade
lighter; disabled takes `DISABLED_FILL` without its band, its text at 55 %, but a build card is never
dimmed. `InkBox.slab` draws the same slanted box into any `Pen` (the build cards' strips, the drone
meter's slots). Its border is ink but where `border_color` says otherwise: a selected deploy card's
is cyan (**Battle HUD**).

**The outline rule.** Paper or yellow text takes an ink outline only over a bright fill or over the
world: the meters' digits and Expedition's label (5 px), the housing meter's digits and a busy
building's meter's words (2.5 px), the Battle log's destruction on its orange block (5 px, its word 2.5), the queue head's words (2 px), the debug row's "DEV" (2 px). Text on the dark panel,
on paper or on an ink strip takes none, and ink text on a bright fill (Build, Place, the selected
tab, the toast, the bursts) needs none. A label's `outline_size` is four times the outline's width in
pixels (`OUTLINE_PER_PX`), since the font's stroke reaches a quarter of `outline_size` out from each
glyph.

**Scroll bars.** No scroll bar shows in the base's HUD: every scroll hides its bar where a fade at
its cut edge already says there is more (`StripFade`): the build panel's, the army panel's and the Battle log's card
strips at their left and right, the army panel's queue column at its top and bottom (`vertical`),
the battle's tray too; the system map's sheet hides its own. The theme still draws `HScrollBar` and
`VScrollBar` in the style, as the safe fallback for one that shows: a trough's fill in a 2 px ink
border, 12 thick (`SCROLL_BAR`), its grabber paper in a 2 px ink border (yellow while held),
`StyleBoxFlat`s, so a scroll builds nothing.

**Touch sizes.** The tabs are 56 tall and at least 110 wide (`TAB_SIZE`), their words setting the
rest, the close buttons and the gear 56×56, Build 150×72, Train 176×72 (compact on a 16:9 screen: Build
108×72, Train 112×72) and Expedition 220×72, the Train panel's chooser chips 184×56 (`CHOICE_SIZE`), the
place bar's
Cancel and Place 170×72; the build cards 204×224; the settings panel's sliders, Mute and close 56
tall, the info panel's Upgrade 72 tall, its Train, Make or Research 150×72 at least (`ACTION_SIZE`)
and its Move 120×72 (`MOVE_SIZE`); the army panel's cards the build cards' 204×224 and its queue's
cancels 56×56 (`CANCEL_SIZE`, round a 40 px square); the Log button 124×56 (`LOG_SIZE`), the Battle log's Replay 56 tall and
255 wide, or 124 beside its reason when refused; the system map's Scan 56 tall and at least 200
wide, a planet's tap target 72 across at least, its sheet's Back 170×72 and Attack 300×72 (narrow,
Attack takes the row's width beside Back). In battle (**Battle HUD**): speed 96×64 and End 140×64, Keep
fighting 220×72 and End battle 200×72, Return 300×72, the deploy cards 112×132. A button grows past its size when its words
need more.

The `hud_directions` scenario is the HUD's gallery: the top bar, the info panel at a top level, on a
defense and on a producer below its top, the build panel, the training page, a held card and the locked cards in eight shots
(`tools/harness/README.md`).

## Layout

`setup(catalog)` builds the theme (its build card variations from the catalog's categories), the
build panel, then, under a root `Control` carrying the theme and laid out on the safe area (**Safe
area**), every other part. The root comes after the panel, so its parts draw over the panel.

| Part | Where | Contents |
| --- | --- | --- |
| Top bar | top, `MARGIN` (16) in, a column across the width | First row, from the left: a meter per resource in catalog order, then the drone meter (**Top bar**). The army's housing is not here: it shows in the training facilities' UI (**Info panel**, **Army panel**). |
| Train button | bottom right, `MARGIN` from the safe area's corner, 176×72 (`TRAIN_SIZE`) | "TRAIN" in Bangers 38, ink on cyan with its band (`TrainButton`: Build's shape, the cyan of the info panel's Train, the selected and the safe), after the army's sticker (`HudIcon` "army", 40 across, 18 in from its left, sinking with the button); a starburst as Expedition's centered 21 px in from its top right corner (`TRAIN_BADGE_AT`, so it keeps inside the margin) counting the units and abilities queued in every producer and the Foundry, hidden at none. Opens the army panel as the Train panel (**Train panel**). Shown and hidden with Build (`_show_buttons`). Compact where the full pair leaves the info panel no room (**Info panel**): 112×72, `TrainCompact`, 12 px round its word, no sticker, the badge kept. |
| Build button | bottom right, left of Train, 16 px between them (`BAR_GAP`), 150×72 | "BUILD" in Bangers 38, ink on yellow with its band; opens the build panel (**Build panel**). Hidden while placing or painting, and while the build panel or the army panel is open. Compact with Train: 108×72, `BuildCompact`, 12 px from Train (`COMPACT_GAP`). |
| Expedition button | bottom left, `MARGIN` from the safe area's corner, 220×72 | "EXPEDITION" in Bangers 38, paper outlined in ink (5 px) on raid orange with its band, with a starburst 54 across (`HudIcon` "starburst", yellow) centered on its top right corner: the open fields' count in `BadgeText` (Bangers 24, ink), turned 8 degrees, hidden at none. Emits `expedition_pressed`. Hidden while placing and while the build panel or the army panel is open across its corner (`_show_expedition`). |
| Build panel | bottom, the screen's full width | Slides up over the bottom of the screen (**Build panel**). |
| Place bar | bottom center | The floating panel holding `Cancel` (paper) and `Place` (170×72); `Place`, yellow, is disabled unless the ghost is valid. While walls are painted it reads `Done`, cyan, and is always enabled: there is nothing to confirm. |
| Info panel | bottom, 716 wide, between Expedition and Build | The building's picture on its tile, its name, its level's chip and the close button; a row per stat with its mark and bar; Upgrade (or its progress while busy, or "MAX LEVEL"), Train, Make or Research, and Move (**Info panel**). |
| Battle log button | top right, under the gear, 16 px below it (`LOG_GAP`), 124×56 (`LOG_SIZE`) | "LOG" in Bangers 27 in ink on paper (`LogButton`, slanted, a 5 px shadow), a secondary button, after the `damage` mark, a blast, 34 across, sinking with it. Opens the Battle log (**Battle log**). It stands there because the bottom corners are full at a phone's measure (on a 16:9 screen Build and Train are already compact beside the info panel) and the top left is the meters' and the debug row's, while the column under the gear is empty, inside the thumb's reach and clear of every panel but the settings, which open over it. Hidden while Expedition is. |
| League button | top right, under the Log button, 14 px below it (`LEAGUE_GAP`), the same size and look | The badge of the player's league (`HudIcon.league_badge`, 28 across, its small build), which changes as their points cross into another, and the points in Bangers 27, "1,000", compact from 100,000 on ("101K"). Opens the league (**League**). Hidden with Log, and while there is no card of the player's from a server: with no backend, before the first sync, and once the sync has stopped. |
| Shield chip | top right, under the League button, or the Log button while there is none, 14 px below it (`SHIELD_GAP`) | While the player's shield stands: the `shield` mark at 30 px and its time left (`Format.duration`) in Bangers 24 in ink on a paper chip (`ShieldChip`, slanted, a 5 px shadow), set by `set_shield(until)` and counted down by the refresh the second's tick makes, never per frame; it goes as the shield ends. It stands there because the top row has no room for it on a phone (the meters and the drones reach nearly to the gear) and the bottom corners are full, while under the Log button the screen's edge is free above every bottom panel. It stops a touch on it, as the meters do. |
| League | the middle of the screen, over the dimmed base | The player's league and the board (**League**). |
| Alliance button | bottom left, above Expedition, 20 px over it (`ALLIANCE_GAP`), 190×56 | "ALLIANCE" on paper as Log is, an emblem's plate at its left, and a starburst counting those who ask to join for a leader or officer to answer, and the chat's unread lines. Over its emblem at the other corner, inside the margin so that no screen cuts it, turned the other way, a cyan starburst (`ACCENT`, as Donate is) counts the requests for units the player can donate to now. Opens the alliance (**Alliance**). There with Expedition, but hidden while online play is off; with no session it opens all the same, and the panel says why. It stands here because the top right column, with the league and the shield, would have had it wider than all the rest and its burst on the league's points. |
| Alliance | the middle of the screen, over the dimmed base | The player's alliance, or how to come into one (**Alliance**). |
| Defense report | the middle of the screen, over the dimmed base | What happened while the player was away (**Defense report**). |
| Battle log | bottom, the screen's full width | Slides up in the build panel's place: the battles kept, a card each, with Replay (**Battle log**). |
| Army panel | bottom, the screen's full width | Slides up in the build panel's place: a producer's training, the Foundry's making or the lab's research, its cards beside a queue column (**Army panel**); opened by Train, the Train panel, a tab per training building type (**Train panel**). |
| Toast | top center, 96 down (`TOAST_TOP`), clear of the top bar; while the system map is open, in its header (**Messages**) | A yellow caption box with its kind's mark and a line (**Messages**), that fades out after 1.8 s over 0.6 s, then hides. |
| Settings gear | top right, `MARGIN` from the safe area's corner, 56×56 | The gear (`HudIcon`'s `gear` mark, 36 px, in ink) on paper (`GearButton`, slanted, a 5 px shadow); toggles the settings panel under it (**Settings**). |
| Debug row | debug builds only (`OS.is_debug_build()`): under the top bar's row, at the left | A "DEV" label (Lilita One 14, dim, outlined over the world) over its gray chips, 132×40 (`DEBUG_SIZE`; `CARD_DISABLED`, a 2 px ink border, dim Lilita One 16), 10 apart: Practice raid, which emits `practice_pressed`, Template base, which emits `template_pressed`, Reset base, which emits `reset_pressed`, and, on the in-process fake alone (`main.gd` shows it), Raid me, which emits `raid_pressed`, and Skip war, which emits `skip_war_pressed`: the search answered, or the war in its next phase, at once. Demoted so a tester never takes them for the game's; the only text under 17 px. |

The army panel is built after the build panel and before the root, outside it like the build
panel, and so is the Battle log. `add_screen(control)` adds a full screen (the sector
map) under the root, so it sits on the safe area and takes the theme, and moves the toast after
it, so a toast shows over it, and connects the map's `toast_zone_changed` to `place_toast` and its
`toast_held` to `hold_toast`, which keeps the toast hidden while the map's way in or out shows a
still picture of the screen that carries it (its fade runs on; let go, it shows again if still up). The place bar and the info panel are anchored to the bottom edge and grow upward
(`_anchor_bottom`).

The game is landscape only (`window/handheld/orientation`). Under the `aspect` expand stretch the
visible rect is never narrower than 1,280 px: a screen squarer than 16:9 grows taller (a 4:3 tablet
is 1280×960), one wider grows wider. Only the safe area takes width away; the system map frames its planets in what is left
(**System map**). Portrait fits none of the bottom panels, the top bar or the system map.

## Top bar

**Meters.** One per resource, 236×48 (`METER_SIZE`), hidden while the resource's capacity
(`state.capacities()`, **Refresh**) is 0, so antimatter appears once something stores it. Each meter
stands on its own, 18 px from the next (`METER_GAP`), with no strip behind them; the drone meter ends
the row. A meter's trough (`MeterTrough`: the trough's color, a 4 px ink border, a 5 px hard shadow,
slanted -14 degrees; `Hud.meter_trough`) runs from 22 px in (`METER_TROUGH_LEFT`) to the meter's right
end, 5 px in from its top and bottom (`METER_TROUGH_INSET`), under the resource's icon, a sticker
standing alone at the meter's left (`Hud.meter_icon`, `METER_ICON`; **Icons**), over the trough's
left end. Inside the trough's border a fill grows from the left to `amount / capacity` of
the track (full at the cap), resized only on `refresh`: the meters' stripes (`Hud.Fill`, **Army
panel**, "Progress fills"), a `TextureRect` tiling an 18×18 mask (a 45-degree band 9 wide, built
once, `_make_stripe`) through `meter.gdshader`, which mixes the resource's color and a lighter tint
of it (60 % toward white, `METER_LIGHT`) by the mask, cuts the stripes to the trough's slanted sides
and to the fill's width, and ends the fill in a 4 px ink line. So nothing clips the fill and no
second border is drawn over it. The amount, `"750 / 1,000"` (`Format.short`: in full below a
million, then `"1.2M"`, `"4M"`, `"12.5M"` and from a thousand million `"1.2B"`, one decimal cut and
its `.0` dropped; the cards and the info panel keep full numbers where they fit), set only when the amount or the
capacity changed, sits right-aligned 18 px in from the meter's end (`METER_TEXT_RIGHT`), clear of the
icon, in Bangers 26, paper with a 5 px ink outline. **Full:** when the amount reaches the cap, a 2 px
yellow line runs inside the trough's border (the shader's `full`) and the digits turn yellow, set
only when that changes (`_set_full`). With the dev cheats on (`Hud.cheats`, set by `main.gd`) every
meter shows, full, reading `∞` (Bangers has no `∞`; the meters' fallback, the engine's font, draws
it, **Theme**), with no full state. A meter costs five draws: the trough, the stripes, the amount
and its outline, and the icon.

**The meters move.** The stripes are drawn through `meter.gdshader`, one `ShaderMaterial` per
meter (its tint, its phase, the track's size, the fill's width, the full state), all on the one
animation clock, `anim_time` (`art-style.md`, **Animation**, "One clock"), so nothing animates them
per frame in GDScript. The stripes drift along the bar, one tile (18 px) every 4 s. Once every 8 s
a glint sweeps across the filled part from left to right in 0.6 s: a hard-edged band 26 px wide,
leaning right at the top, in the paper color at 35 % with a 6 px core at 50 %, each
with a 1 px soft edge (the motion is kept, at half its old strength and less
often, for a value that changes once an hour). Each meter's glint comes a third of the period
after the one before it (`GLINT_STAGGER`), so they never flash together. When a refresh finds a
meter's amount dropped (a purchase), or
risen (a payout, an offline catch-up, loot) by more than 1.5 times what the resource produces in
the seconds the state advanced since the last refresh, counted as at least one and at most five
(`FLASH_RISE_TICKS`, `FLASH_MAX_SECONDS`) and rounded up to a whole unit, since a slow trickle
still rises a whole unit at a time, its whole fill flashes once, brightening 45 % toward white
and fading back over 0.25 s (`flash_time`, set to `Motion.clock()`). The per-tick trickle, a
stalled tick's included, never flashes; a longer gap's catch-up does. The first refresh only records the
amounts, and under the cheats, whose meters read `∞`, nothing flashes. The glint and the flash
are in the stripes, so the shader's cut keeps them off the border, the shadow and the icon. The
drift's and the glint's periods both divide the clock's hour. The shader adds no draw call
(`art-style.md`, **Cost**).

**Icons.** `HudIcon` draws its icon in `_draw`, and only when it is built or resized. The three
resources, the drones, the abilities' effects and the league's badges are **emblems**: pictures of models, not drawings (below). Every other icon
is vector, from no asset file: set A, "Sticker" (decided 2026-12-07, from three rendered sets; the
board and the specification, `gen_icons.py`'s table and `svg/A-<name>.svg`, are kept outside git
under `tools/harness/out/ui-icons/`). Each icon is a chunky object in full color, laid out on a
64-unit box (`ICON_BOX`) fitted to the rect it is painted into: each part a flat fill in one of the
icon's three colors (its body's, its light's and its dark's), or ink, paper or an accent of its own,
with its cel shading over it and a 3-unit ink outline with round joins (a mark inside a part, not on
its silhouette, 0.7 of that); a stroked part over a stroke of ink as much wider. Under the whole icon
its silhouette three times: in ink grown 1.6 units past a 2.6-unit paper keyline, in paper, and the
ink shape again offset (3, 3.6) as the HUD's hard shadow, so the icon reads cut out like a sticker on
the panel, on paper and over the world. **Two drawings**: above 32 px (`SMALL_SIZE`, the rect's
shorter side) the large one; at 32 and under the small one, with no keyline and no shadow, a
4.6-unit outline, its fine details dropped and its strokes 1.25 times as wide. The size the icon is
drawn at picks the drawing, not the caller. Curves are sampled to stray at most 0.04 units (under a
tenth of a pixel at 128 px); a part's outline is drawn as the part grown half its width in ink under
the part shrunk half its width (`Geometry2D.offset_polygon`, round joins), its shading cut to it, the
same pixels as an outline stroked over them. The sticker's edge and shadow reach past the rect by up
to about a tenth of its side (`HudIcon.extent_of`, `drawn_rect()`).

An icon has its own colors: a caller passes none. **A role's one color** (`tint`, `paint`'s
`tint`; transparent, the default, for none) prints the whole mark in one color, its ink and paper
marks in ink against a light tint and in paper against a dark one: the cross in paper on every red
close button and queue cancel (`Hud.add_cross`), the gear in ink on its paper button, the Mute
button's speaker in ink on paper and its muted speaker in paper on the alert red, the padlock in
paper (with an ink shackle and keyhole) on a card's yellow lock strip, and a star not won in the
trough's violet (the battle's status) or the result's dim violet (`BattleHud.UNWON`). **Grayed**, an
icon takes the locked cards' shader (`locked.gdshader`, as its control's material): a locked army
card's ability emblem, a spent deploy card's, the icon sheet's grayed column. Nothing in the HUD
stands on a coin or a disc.

**Emblems.** The kinds **metal**, **crystal**, **antimatter** and **drones**, and the abilities' effects
**swarm**, **emp** and **strike**, and the league's tiers' badges **league_1** to **league_6** (`HudIcon.EMBLEMS`;
`HudIcon.league_badge(tier)` names a tier's, one past the sixth the sixth's), are photographs of comic models on the material
kit (`src/game/models/emblems.gd`; `art-style.md`, **Emblems**), so a resource or an ability has one
face wherever the HUD shows it, the same world's as the buildings
and the troops: **metal** three steel-blue ingots stacked two and one, a bright bevel round each top
(small, one chunky ingot, its light top, bevel and stamp); **crystal** a cluster of magenta-violet
shards on a low rock, the harvester's crystal; **antimatter** an atom, the old icon's idea built as an object: a glossy
indigo-blue core with a white highlight in two thick hot pink rings crossed as an X, passing in front of
it and behind, with yellow electrons (small, the core larger, no electrons), its blue core and its X
parting it from the crystal's magenta shards and from a ringed planet; **drones** the construction drone simplified, its orange saucer and
canopy, a big cyan lens on its nose and four rotors in plain cream guards; **swarm** (the repair swarm) a
chunky nanite-green hexagon turned three quarters to the camera with a white cross on its face, smaller
nanites tumbling round it; **emp** (the EMP burst) a solid charge seen three-quarter on, an electric blue
canister wound with copper coils under a glowing cyan cap, one big white-hot lightning bolt sheathed in
cyan leaping up off the cap and a small one out of each side, none crossing, the whole standing on its shock wave, a blue disc ringed in yellow lying on the ground; **strike** (the
orbital strike) a long cream warhead, its red nose down and forward, four swept red fins and a big flame
licking back behind them in three bands, diving at the red-and-white strike marker lying on the ground a
clear drop below; **league_1** to **league_6** rank chevrons in thick beveled metal that gain rank with each tier
(`art-style.md`, **Emblems**). The abilities' pictures are edged with more care than the rest: their silhouettes
are closed first, so the white edge runs round each picture as one smooth line over narrow gaps between
parts, and their ink line is drawn round the silhouette in the edge pass rather than left to the models'
ink shells, which a small part shows only on some sides. A badge has no ink from its model at all: its line is
drawn in the edge pass, one width round the silhouette and the same round each part where it passes in front of another, and the same along the seams of a stack of chevrons. The pictures are baked, never
rendered while the game runs: the `bake_emblems` scenario (`tools/harness/run.sh bake_emblems
--rendered`) renders each model four times over its picture's side with MSAA, shrinks it, fills the
gaps it encloses with ink (between the atom's rings and its core), edges it round its outer silhouette
and writes them into one sheet, `assets/textures/emblems.png` (1280x992; 6.5 MB in video memory with its mipmaps), committed with its `.import`
(lossless, mipmaps on) and preloaded by `HudIcon` (`EMBLEM_TEXTURE`), so the meters have them on the
first frame drawn (the `hud_emblems` scenario). The bake depends on the GPU and its driver: rebaked on
another machine the sheet comes out a little different, so it is rebaked only when an emblem changes.
Beside the sheet the bake writes the models' fingerprint (`emblems_fingerprint.txt`), which the
`bake_emblems` scenario checks headless, so a model or a look changed without a rebake is caught; the
`icon_sheet` scenario checks the texture is the layout's size (`EMBLEM_SHEET_SIZE`; the pens map
texels by the texture's own size) and every tier's cells lie inside it, and that every tier of the shipped league
has a badge.

Each emblem is baked in **seven tiers** (`EMBLEM_TIERS`): its small build at 36, 48 and 72 px, its large
build at 56, 72, 104 and 160; the abilities in an eighth too, 224 px, for their cards' pictures on a
phone (a make card's picture is 138 canvas units across, 224 physical px at 1.625). A tier names the
first emblem it holds and the one after its last: the badges have rows of their own in the same seven sizes,
under and beside the others', since one row of thirteen would be wider than the sheet. The **build** follows the icon's size in canvas units: at 32 and under
(`SMALL_SIZE`) the small build (fewer parts, fatter, flat surfaces, lighter tones) under a heavier line
with no keyline and no shadow, as the set's small drawings; above it the large build with the cards'
sticker (a paper keyline, ink past it, the ink again as the hard shadow; at 104 px the keyline 4 px, the
ink 2.8 and the shadow (3.4, 4), at 160 the keyline 6, the ink 4 and the shadow (5, 6), less in step
below, the same on every screen; the abilities' pictures at 104 px and over take the troop pictures'
lighter edge instead, the keyline 4 px, the ink 2.5 and the shadow (3, 3.5) at 160 and in step with
their side, so the sticker does not weigh on their cards' blocks). The **resolution** follows the physical pixels the
picture covers: its size in canvas units times the canvas's scale on the screen (the control's
transform within its canvas times its viewport's to the screen, read when the pen draws, as the control
is built or resized; `Pen.draw`, `emblem_tier_for`), and the picture is the smallest tier of its build
at least that large, or the build's largest. So a picture is never enlarged while a larger one exists
and is shrunk by at most about 1.5: on the 1280-wide screen the cost rows' 20 and 24 from 36, the loot
chips' 28 from 36, the result's 34 from 56, the meters' 52 from 72; on a phone at 1.625 from 48, 48,
72, 72 and 160; on a 1536-tall tablet at 2.13 from 72, 72, 72, 104 and 160. A window resized later
keeps the pictures picked until the control redraws. Each is sharpened a little after it is shrunk. A picture is drawn over the
icon's square grown 15 % of its side each way (`EMBLEM_GROW`; a small tier's 8 %, `EMBLEM_GROW_SMALL`,
so a cost row's digits keep clear of it: the picture holds its edge and some room inside its square),
sampled through its mipmaps (a `CanvasTexture` with `LINEAR_WITH_MIPMAPS`); its transparent texels
carry the ink's color, so neither filtering nor a mipmap fringes its edge. What it covers, for the
layout checks, is its picture's used part (`extent_of`, read from the sheet once). An emblem takes no
`tint`; grayed, it takes `locked.gdshader` as any icon. The flat drawings the set had for them are gone.

The set's kinds, by the set's names where the HUD's differ: **army** (the set's "housing") a figure in orange, a head with a cyan visor over its shoulders;
**clock** a paper face with a shaded half and an ink hand; **lock** a yellow padlock, a paper shackle,
an ink keyhole; **star** a yellow five-point star, a light facet and two dark; **skull** a paper skull
with ink eyes, nose and teeth; **gear** a paper cog round an ink hole; **cross** (the set's "close") a
red "x"; **chevron** a yellow chevron, its upper arm light; **alert** a red disc with a paper "!";
**info** an indigo disc with a paper "i"; **hull** a green shield, its right half dark, a paper "+";
**damage** a red eight-point blast round a yellow core; **range** two cyan arcs from a yellow dot;
**rate** (new: the info panel's "Fires every") a paper stopwatch with a yellow crown and a red bolt;
**targets** a paper reticle round a red dot; **hidden** a paper eye with a violet iris, slashed in red;
**speaker** a paper speaker with two sound waves, **muted** the speaker with a red "x"; **shield** a blue shield, its right half darker, with a paper star
at the large sizes; **scan** a
navy screen with a cyan sweep, a cyan ring and a yellow blip. The unit classes by their crew
(`catalog.unit_crew`), kept on the icon sheet (`icon_sheet`; the army panel's cards and queue show the
unit's own picture, **Pictures**): **human** an orange helmet with a cyan visor, **piloted** an orange
tank, a cyan window on its turret, three paper wheels, **autonomous** an orange robot head, cyan eyes on
an ink visor, an antenna. An ability's picture is its effect's emblem (**Emblems**, above;
`catalog.ability_effect`, set by `Hud.show_ability_glyph`), on the making and research cards, the making
queue's entries and the battle's deploy tray and result; a spent or locked card grays it with
`locked.gdshader` as any icon.
Any other kind draws a cyan gem. **starburst** is a count's badge, not an icon of the set: a
12-point burst, its inner radius 74 % of its outer (`BURST_INNER`), turned 10 degrees, flat yellow in a
2.5 px ink outline over a 3 px hard shadow, both in pixels whatever its size (the Expedition button's
count, a build card's count). `HudIcon.paint(pen, kind, rect, tint)` adds one to a `HudIcon.Pen`;
`show_icon(kind)` swaps a control's icon in place, redrawing only when it changed.

On a meter the resource's icon stands alone at the meter's left, 52 px (`METER_ICON`), 3 px left of
it (`METER_ICON_LEFT`), over the trough's left end, a little larger than the 48 px room it keeps clear
(`METER_DISC`): its edge and shadow end before the amount's digits and before the drone meter's first
slot (`hud_layout`, `drone_meter`). The resource icons are bare at 24 px in a build card's cost row,
told apart there by shape (the ingot, the shards, the crossed orbits) as much as color. **army**, on the
training header's housing meter (**Army panel**), stands alone at 40 px (`HOUSING_ICON`) over the
trough's end.

**One draw call each.** The renderer draws every `draw_colored_polygon` and `draw_polyline` on
its own, so an icon drawn with them would cost a draw call per part. `HudIcon.Pen` builds a whole
icon, the drone meter's slots, a card's drawn parts (its cost row's emblems among them) or an `InkBox`
as one triangle array instead
(`RenderingServer.canvas_item_add_triangle_array`, per-vertex colors; `draw_on` for a style box's
canvas item): fills triangulated with `Geometry2D.triangulate_polygon`, strokes as quads with mitered
corners (capped at three times their width), and in place of the renderer's antialiasing a 1 px
feather that fades to nothing along every stroke and shadow. Fills are left hard, since their
outlines cover their edges; the halftone's dots are six-sided fans with no feather (`add_dot`), and
a shade blends a color per point across a convex polygon (`add_shade`, the strip's fade).
An emblem is two triangles over its picture (`Pen.add_emblem`, never kept, nothing to tessellate): a
pen holding one draws its whole array through the emblems' sheet, each emblem's points on its
picture's texels and every other point on the sheet's white block (`EMBLEM_WHITE`), whose white leaves
a point's color as it is, so a card with three resources in its cost row is still one draw call.
An icon of the set adds its parts as filled regions only (`HudIcon._fill`): every outline, stroke
and silhouette is a polygon from Geometry2D's offsets (round joins), a region with a hole cut in two
across it, each filled shrunk half a pixel and feathered a pixel out, so every edge is antialiased.
**Each icon is tessellated once.** `HudIcon.paint` keeps every kind it has drawn at each side in each
tint (`_drawings`, keyed "kind:side:tint"): its triangles three points at a time, no indices, for a
square at the origin, and their colors. The side is the rect's shorter side rounded to a whole
pixel; a rect that is not square takes that square centered in it, and a rect at a fraction of a pixel
puts the square there, fraction and all. Painting a kept icon only copies its arrays into the pen,
moved to the square's corner (`Pen.add_triangles`: one native transform and two appends; the kept
arrays are copied, never handed out or changed), and a pen holding one draws unindexed, what was
added before it moved over in order (`_flush`). The kept drawings are bounded by bytes
(`DRAWINGS_BYTES`, 4 MB: a point eight bytes, a color sixteen), the oldest dropped first past it; a
walk through the base's panels and the battle's tray keeps about thirty-five, 1.3 MB (every kind at four
sides would already fill the limit, so a new size for every icon is not free). On the Mac a kept icon paints in
about 0.003 ms at 24 px and 0.006 at 48; tessellating one, the first time, 0.2 ms at 24 px on average
(0.44 at most) and 0.65 at 48 (2 at most, the set's old ringed orb), its sampled curves thinned to 0.12 px for
its size first (`_thin`). An icon is a few hundred to a few thousand triangles. A control's icon is
painted again only when it is built or resized, and a card's drawing when it is laid out again or its
state changes. `Pen.triangle_count()` says how many triangles have been added, for the harness (`icon_sheet`).

**Drone meter.** `DroneRing`, at the row's right end, shows how many of the base's drones
(`state.builders_total()`, kept with the capacities, **Refresh**) are free
(`state.builders_free()`). It is a resource meter's twin, built from the same parts, so the theme
styles it as it styles the meters: the slanted trough (`Hud.meter_trough`), the drone icon standing
over the trough's left end (`Hud.meter_icon`), its edge and shadow ending before the first slot, and
"free / all"
right-aligned 18 px in from the end in `MeterText`. The trough is divided: the slots fill its left
part and the count has its right part to itself, so no slot is ever drawn under a digit. From 62 px
in, a slanted slot per drone (-14 degrees, as the trough), 15 px wide and 4 apart, 22 tall, in a 2 px
ink border (`InkBox.slab`): free slots in the select cyan, busy ones in the panel's color; at a low
count they keep their size and stay left. The count's room is as wide as the widest count up to the
most drones the data allows, measured in `MeterText` when the theme reaches the meter (52 px for five:
"5 / 5" is as wide as any), 12 px (`COUNT_GAP`, the outline reaching 5 into it) clear of the last
slot's slanted edge at the most drones (`DroneRing.most_drones`: each type's most builders at any
level times the most of it at any Command Center level; five Drone Bays, so five), and the meter is
as wide as that needs: 238×48 for five. A count wider than its room would grow left, over the slots,
where the harness's check sees it. Like a resource meter it costs five draws: the
slots, the text and its outline, and the icon; the slots are one triangle array (**One draw call
each**), redrawn only when `refresh` changes a count (`set_counts`), never per frame. The "All drones
are busy" toast and the cards' "No free drone" also name the drones.

## Refresh

`refresh(state, selected_id, placing, ghost_ok, painting)` is called by `main.gd` once in a
frame after the tick or any state change (`main._process`, `input-camera.md`), and on every
selection change; `painting` is `PlacementController.is_painting()`, which turns `Place` into
`Done`. It updates the meters, the drone meter, the Expedition button's badge (the field count
less the sector's cleared fields) and the Train button's (the units and abilities queued, counted
with the capacities, once per `buildings_revision`, which every command and every unit trained or
ability made moves), each text set only when what it shows changed, then:

- **placing** (painting included) → the build panel closes, as does the Battle log, Build hides and the place bar shows;
- **a building selected** (`selected_id` in `state.buildings`) → the build panel or the Battle log closes and the
  info panel shows, unless the army panel is open on that building;
- **otherwise** → neither bar nor panel shows; Build and Train do, unless the build panel is open.

Build and Train hide together (`_show_buttons`), and Expedition and Log (`_show_expedition`): while
placing and while a bottom panel is open (`_bottom_free`).

The army panel belongs to the building it opened on: placing, a deselection or the selection of
another building closes it (the Train panel selects the building it acts on, so the same rule holds
for it; on a locked tab it acts on none, 0, and nothing is selected). The cards are refreshed only while the build panel is open (and when
it opens), and only the selected tab's, the buildings counted by type once for every card's
"built / max". The army panel's content is rebuilt after `BaseState.changed`, which the HUD
connects to itself from the state `refresh` is given (`_watch`): a change marks it stale, and the
next `refresh` (`main.gd`'s, at the end of that frame) rebuilds it once however many changes came;
and when it opens: the housing meter, the cards, the queue (copied once by `queue_of` and kept
until the next change; its entries set again only when the copy differs from the queue shown) and
the research's words. A `refresh` while it is open with nothing changed, the one-second
tick's, only counts down (`_tick_army`): it reads the head's `training_status` and
`training_seconds_left`, or `research_seconds_left`, none of which copies anything, and sets the
head's or the research's time left and its progress fill (a size and a shader uniform) only when
the value it shows changed. So a tick with no state
change copies nothing from the state and builds one short string, the new time left, while a
countdown runs; a tick that changes the state (production paid, a unit trained) emits `changed`
and rebuilds.

What the buildings add up to, the capacities (`state.capacities()`), the builders' total and the
busy ones, is read once and kept with the `BaseState` and its `buildings_revision`
(`core-economy.md`) it was read at, until either moves; the production rates
(`state.production_rates()`), which the meters' flash weighs a rise against, are read once per
revision and only when a meter rises. So a refresh with no building changed reads none of them
again. The info panel rebuilds its text only when the building, its level, its target, its
seconds left, the state, its revision, the army's housing or the stock changed; its upgrade
button's check (`state.check_upgrade`), which the resources move, runs on every refresh.

`refresh_placing(state, selected_id, placing, ghost_ok, painting)` takes `placing_changed`,
which fires when placement begins or ends and on every move of the ghost
(`main._on_placing_changed`). While the place bar is already shown it only enables or disables
`Place`; when placement begins or ends it does the full `refresh`, which swaps the bottom part.
A ghost drag therefore never recomputes the top bar or re-runs `check_can_build` for the menu;
they catch up on the next state change or tick.

## Build panel

**Opening and closing.** Closed at start. The Build button opens it; opening it over a selected
building's info panel, or over the army panel, first emits `close_pressed`, as the info panel's
Close would, so the two never show together. It spans the screen's full width and owns its bottom
edge: while it is open Build, Train and Expedition are hidden (they come back as it closes, unless placing
has begun), and its own close button closes it, as do picking a card, starting placement or
painting, and selecting a building in the world (`refresh`). `is_menu_open()` is true from the press
that opens it until the one that closes it. It slides by a `Tween` on its position: up from below
the screen's bottom edge over 0.18 s (`MENU_OPEN_SECONDS`, cubic ease out), down over 0.14 s
(`MENU_CLOSE_SECONDS`, cubic ease in), after which it is hidden so it blocks nothing; a new slide
kills the one under way. A resize, or a new safe area, while it slides open stops the slide and sets
it open on the new bottom edge (`apply_safe_area`). Once up, a panel rests on its anchors, so it
stays on the bottom edge if its content's height changes; the slide aims at its minimum size, which
has caught up with its content before its size has (`_slide`, which the army panel shares).

**Shape.** A `PanelContainer` under the `CanvasLayer` itself, outside the root: it spans the
screen's whole width and reaches its bottom edge, and a `MarginContainer` pads its content into
the safe area (`apply_safe_area`). It is 336 px high at 720p (`MENU_HEIGHT`), never more than
47 % of the screen's height (`MENU_MAX_SHARE`, so 336 at 720p), and grows upward if its content
needs more. The docked panel's shape (`BuildPanel`, **Shapes**): the panel's fill, a 6 px ink line
along its top, no border or shadow, the halftone in its top-right corner; its content reaches its
sides, so the card strip runs to the safe area's edges.

**Tabs.** The top row, 18 px in from either side: one toggle button (56 tall, at least 110 wide,
Bangers 27 in ink on paper, slanted -10 degrees, a 5 px shadow) per `catalog.categories` id, in that
order, labeled with `catalog.category_name`, in one `ButtonGroup`; then, at the right, the close
button (56×56, alert red with the `cross` mark in paper, slanted -10 degrees, a 5 px shadow,
`add_cross`: the one close button every panel has). An unselected tab is paper (`TabButton`); the
selected one is cyan with its band, raised 5 px (`TabSelected`). The first is selected when the HUD
is built; the selection is remembered while the game runs (not saved). Selecting a tab shows the
cards of the `catalog.menu_order` types whose `catalog.category_of(type)` is that tab, in
`menu_order` order, scrolls the strip back to its start, and refreshes those cards from the last
state `refresh` was given. Pressing the tab that is already selected scrolls its strip back to the
start, a tween of `scroll_horizontal` over 0.2 s (`STRIP_RETURN_SECONDS`, cubic ease out), which
selecting another tab stops; the tab stays selected.

**Cards.** Under the tabs, a horizontal `ScrollContainer` of cards across the panel's whole width,
scrolled by a drag, with no visible scroll bar (`SCROLL_MODE_SHOW_NEVER`): the cards 18 apart
(`CARD_GAP`), with room round them for the bursts above and the shadows and turns below and at the
end (`STRIP_ROOM`). Where more cards lie beyond an edge, the strip fades into the panel's color over
its last 96 px at that edge (`StripFade`, `FADE_WIDTH`): an overlay that takes no touch and draws,
as one triangle array, a shade from clear to the panel's color and the panel's own halftone dots
carried on over it at the fade's strength, so no card is cut off hard mid-picture; it redraws only
when a scroll or a change of the shown cards shows or hides a fade, never on each step of a drag. Every menu type gets a card when the HUD is built; a
tab only shows or hides them. A card is 204×224 (`CARD_SIZE`): paper with a 4 px ink border and a 7
px shadow, turned -1.1 degrees, or every second card in its tab +0.9 and 3 px lower (`CARD_TURNS`,
`CARD_DROP`); its content turns with it. Its shape (a `card_variation`, an `InkBox` per category and
turn) draws its header block, 120 tall across its top (`CARD_HEADER`): the category's color with its
lighter band (the color 45 % toward white over 44 % of the block, on a 118-degree cut) and ink
halftone dots (a 2.35 px dot every 10 px at 30 %), a 4 px ink line under it. On it:

- the building's picture (**Pictures**) filling the block: the part of its 160 px texture from 10 px
  down to 143 (`PICTURE_CROP`, the model and a little of its margin, through an `AtlasTexture`,
  `Hud.framed`), as large as the block's 120 px height allows, about 144×120, so the model reads as
  large as the mock-up's; until the picture comes, the block alone;
- the display name on an ink strip (Bangers 23 in paper, `InkCardName`; the strip 14 px wider either
  side, slanted -8 degrees, turned -2) across the block's foot, overlapping it by 16 px; a name wider
  than 172 px (`NAME_MAX`) is cut with an ellipsis;
- its count in a yellow starburst 62 across (`HudIcon` "starburst") centered on the card's top right
  corner, overlapping it, `"0/2"` (`BurstText`, Bangers 21 in ink, turned 10 degrees): the buildings
  of its type, counted once for every card by `_refresh_entries`, over
  `catalog.max_count(type, state.cc_level())`;
- under the strip, the level 1 cost: each amount (Lilita One 22 in ink, `InkCardCost`) after its
  resource's icon, bare in full color at 24 px, or "Free"; a cost the base cannot pay has its number
  in the shortfall red (`SHORT`). The row always fits inside the card's border, on one row, the card
  never resized: measured with the theme's fonts when the card is built (`_cost_fit`), it takes the
  first of `COST_FITS` that fits, full numbers at 22 with 24 px icons, then numbers at 19
  (`InkCardCostSmall`) with 20 px icons and less room between, then those with the compact numbers
  (`Format.compact`: "250", "2.5K", "10K", "1.2M", rounded up to the next tenth, so 1,050 reads "1.1K"
and a cost never reads cheaper than it is), never under 17 px; the three-cost Defense and
  Army cards take the last;
- then the build time, level 1's `build_seconds` through `Format.duration` (the dev cheats' times
  show as they do everywhere else) after the `clock` mark (`InkCardTime`, 17 px, `INK_DIM`), or in its
  place, while the card cannot be built, the reason on a strip (`InkCardStrip`, 17 px in paper, 3 px
  ink border, slanted -8 degrees).

What the card draws over its picture (the name's strip, the burst, the last line's strip, a locked
card's strip, the cost icons and the clock) is one triangle array (`Hud.BuildArt`, through
`HudIcon.Pen`), redrawn only when the card's rows are laid out or its state changes; the shape under
the picture is the card's `InkBox`. When `state.check_can_build(type)` fails the card is disabled,
but not dimmed, and its last line gives the reason:

| `check_can_build` | Last line |
| --- | --- |
| `needs_command_center_level` | (none: the card is locked, below; the time stays) |
| `limit_reached` | Max built, in paper on the dark strip (`DARK_STRIP`) |
| `no_free_builder` | No free drone, in paper on alert red |
| `insufficient_resources` | Need N more, in paper on alert red: N is how much of the first resource, in catalog order, the base is short of |
| anything else | `error_text(code)`, in paper on alert red |

**Locked.** A type the Command Center has not unlocked (`max_count` 0 at the current level) is
still listed, in the locked variation: the card `CFCBD8`, the block `8B86A0` with its halftone and
no band, the name strip `4A4560`, its picture at full alpha but grayed halfway toward a violet gray
(`locked.gdshader`, one material shared by every locked card), and over the block a yellow strip with
the `lock` mark (a paper body, an ink shackle) and the Command Center level it needs, "CC 4" (`InkLockText`, Bangers 21 in
ink; a 4 px border and shadow, slanted -8 and turned -3 degrees); no count, and its cost never shown
short; its last line keeps the build time. Only the picture grays (and an army card's ability
emblem): the cost row's icons and the clock stay in full color, so the cost reads. Nothing on a card
fades. `entry_status(type)` keeps the
card's state in words: `"built / max"`, or "Needs Command Center N" (N is level 1's `requires_cc`) or
the reason above.

Pressing a card closes the panel and emits `build_pressed(type)`; a drag across the strip scrolls it
and presses nothing; a held card sinks onto its shadow with its content (`SHADOW_CARD`). The Barrier
Wall, the Defense tab's last card, is a card like any other, and placement paints it
(`input-camera.md`).

**Pictures.** `ModelPreview` renders each type's level 1 model into a 160×160 texture once and
keeps it for the session, and a building at another level when it is asked for one
(`ModelPreview.building_key(catalog, type, level)`, the info panel's, **Info panel**), built from
`BuildingModels.parts_of` at that level and its tier. Such a picture is keyed by the model the
building shows: "type:model level:tier", the model's level being what `BuildingModels.shown_level`
clamps the level to and the tier `tier_of`'s, so levels that show one model share one picture; a
level showing level 1's model is keyed by the type alone, the build card's picture. The model is built for its picture alone, outside `BuildingModels`'
cache, and freed after the readback, and it is built off the main thread: one `WorkerThreadPool`
task at a time (`ModelPreview.PictureJob`) builds its parts (`BuildingModels.parts_of`, bare: the
foundation pad left out, below) and every
array of its meshes (`BuildingModels.mesh_data`, the idle moving parts folded in), which read no
cache, write none and make no resource or node; the main thread only makes the meshes from those
arrays (`meshes_from`, the kit's materials) and the nodes. The pictures come out byte for byte as a
main-thread build makes them. It owns one `SubViewport` with a world of its
own (`own_world_3d`), a transparent background and 4× MSAA: an orthographic camera at the world's
angle (`IsoCamera.PITCH_DEG`, `YAW_DEG`) framing the model's bounds with 7.5 % to spare on each
side (`MARGIN`, room for the sticker's edge), the key light from `main.gd`'s direction and color with no shadow, and an environment with
no ambient and linear tonemapping. The models keep the world's toon materials; their outlines take
a copy of the ink material whose `ink_px` is scaled by 720 / 160, so the line is as many pixels on
the texture as it is on a 720p screen. A moving part stands where `Motion.transform_at(0)` puts
it; a part folded into the body moves on the clock (`art-style.md`, **Folded parts**), and the
picture shows it where the clock had it when drawn. It renders one model at a time, only while the panel is open or the base is idle (below):
the frame that finds a build finished puts the model in front of the camera and has the viewport
draw once (`UPDATE_ONCE`), and the first frame after a draw has happened since
(`RenderingServer.frame_post_draw`) takes the model out of the viewport and has the edge pass draw
once (below); the first frame after that draw reads its image back into an `ImageTexture`, caches it
by key, hands it to the card and starts the next build. A picture is
its own model's however the requests interleave and however the frames come: a frame can pass
undrawn (a window hidden or covered), so the read waits for a draw rather than for the next frame; a
draw can come within a frame before the frame's own (`RenderingServer.force_draw`, as the harness's
rendered runs make while their window cannot draw), before Godot hands the frame's moved transforms
to the renderer, so the camera's and the model's are handed over as the model is staged
(`force_update_transform`); and the model read leaves the viewport at once (`remove_child`), not at
the frame's end, so such a draw never shows it beside the next. (Before, a read the frame after
staging could take the model before it, a blank, or the model misframed, its moved parts astray: the
battle's deploy cards showing part of a building.) The `model_preview` scenario checks it. A build still running when the preview
stops is staged when it runs again; leaving the tree waits for it. Opening the panel, and selecting a
tab while it is open, moves that tab's types to the front of the queue, so the visible cards fill
first. A card shows no picture, only its stripe, until its own is ready. Once every type is
cached the viewports are freed and the node stops processing, so the panel costs nothing more per
frame. A headless run draws nothing: the queue is gone through but no picture is made.

**The sticker's edge.** A picture is cut out like the HUD's icons (**Icons**): round the model's
silhouette a paper keyline 4 px wide (`ModelPreview.KEYLINE`), 2.5 px of ink past it (`EDGE_INK`) and
the same ink shape again offset (3, 3.5) px (`EDGE_SHADOW`) as the hard shadow, in the texture's
pixels, so they scale with the picture wherever it shows (a build card, the info panel's tile, the
queue's tiles, a deploy card, a result tile). It is baked once, when the picture is made, in two
passes, each a 2D `SubViewport` drawn once on a frame of its own after the model's: the first
(`picture_reach.gdshader`, 15 taps a texel) writes each texel's distance along its row to the nearest
covered texel (alpha over a half) within 7; the second (`picture_edge.gdshader`, 31 taps: 15 down its
column for the distance there, 15 at the shadow's offset, one for the model) takes the least of the
distances across and down, the distance to the model, lays each edge over its last pixel, antialiased,
and writes the layers with blending off, straight alpha; that frame is what is read back. 46 taps a
texel in all (it was 675 in one pass). So a picture costs nothing per frame after, and a locked card's
gray (`locked.gdshader`) grays the edge with the picture. The bake adds two frames to each picture and
a readback of 0.1 to 0.2 ms on the Mac. The `model_preview` scenario erodes the edge off before it
compares two silhouettes, and checks every picture carries its keyline.

**No ground slab.** A picture's model is built bare (`BuildingModels.parts_of`'s `pad` false, which
sets `LowPolyMesh.bare` on the body): `Parts.foundation` adds no concrete pad, so the picture is the
building and is framed on it, not on a gray diamond. The world's models keep their pads. A pad a
model builds itself (a defense's own platform, the Hangar's apron) is part of its design and stays.

Units' pictures are keyed `ModelPreview.unit_key(unit, tier)` and rendered from
`UnitModels.build(unit, tier)` the same way, on the same worker thread (the task also works out the
extent of the unit's body in the camera's plane, which frames it), asked for with `request(keys)`,
which puts them at the queue's front and builds the viewport again if it was freed. A unit's
model, too, is built for its picture alone, outside `UnitModels`' cache, and freed after the
readback: the texture is all the picture keeps (the battle builds and caches its own meshes). The army panel asks for its shown
cards' pictures (each unit at its researched level's tier, `UnitModels.tier_of`) when it opens
and on each refresh, and the preview runs while the build panel or the army panel is open
(`_run_preview`); a card is blank until its picture comes (`rendered`). The battle's deploy tray
shares the preview (`Hud.preview()`).

The pictures are also made ahead, in the base's idle frames: `main.gd` calls `prerender(on)`
when the base turns idle (a second after boot, no drag, nothing being placed, no battle, the
system map closed) and when it stops being, and while it is idle the preview runs, one model at a
time, every unit's picture at its researched tier first (asked for when it turns on), then the
build cards' in their order. A panel opened after that finds its pictures made; opened before,
it fills them as it always did. Opening a battle stops the prerender before the battle's HUD runs
the preview for its deploy cards, so it never stops that run. On the Mac the boot's frames stay
under 17 ms while they are made but for the preview viewport's first draw, about 40 ms once; the
base at rest then holds the pictures' textures, about 5.6 MB of video memory, whether or not a
panel opens.

## Info panel

The selected building's panel, the floating panel (`PanelContainer`'s shape, the halftone in its
corner) at the bottom center, `MARGIN` up from the safe area's bottom, between Expedition and Build,
which stay shown, and Train. **One width for every building**: 716 px (`INFO_WIDTH`), narrower only
where the safe area leaves less than that between 274 px (`INFO_CLEAR`: Expedition, its burst and some
room) in from either side of it (`apply_safe_area`). The room it leaves at its right holds Build and
Train: where that is less than 380 px (`INFO_CLEAR_RIGHT`: Train, the gap, Build and room for the
panel's shadow), as on a 16:9 screen (282 at 1280 wide; a 19.5:9 phone has 422), the pair goes
**compact** (`_set_compact`, `bar_compact()`: Build 108 and Train 112 wide, 12 apart, Train without its
sticker; 270 px with the room, `INFO_CLEAR_COMPACT`), which always fits, as the panel leaves at least
`INFO_CLEAR`. So all three buttons show beside the panel at every size. It grows upward with its rows. The target is the chosen
mock-up's `ref-building-selected.png`.

**Header.** At the left the picture's tile, 104 px square (`INFO_TILE`), its block in the building's
category's color with its band and halftone as a build card's header block is, a 4 px ink border
over a 5 px shadow, turned -3 degrees (`PictureTile_<key>_<side>`, `tile_variation(key, side)`: a
variation per category and the abilities' at each tile's side, 104 here, 76 and 44 in the army
panel's queue; the Command Center's category, which has no color, takes the accent), showing **the building at its current
level** (level 1's while it is first constructed) turned with it: `ModelPreview.building_key(catalog,
type, level)`'s picture (keyed by the model that level shows, **Pictures**), the part of its texture from 8 px in on every side (`TILE_CROP`). The tile is never
blank: until the picture is made its block shows alone, and the picture is set when it comes
(`_on_preview_rendered`), whatever the selection did meanwhile; one not made yet is asked for and the
preview runs while the panel waits for it (`_run_preview`). Beside the tile, the name in Bangers 36,
yellow, letters spread 1 px, turned -2 degrees (`InfoName`), then the level on a paper chip ("LV 4",
Bangers 22 in ink, `LevelText`, on `LevelChip`: a 3 px ink border, a 3 px shadow, slanted -8
degrees), "BUILDING…" while it is first constructed; at the right the close button, the build
panel's (`CloseButton`, `add_cross`), which emits `close_pressed`.

**Stats.** Under the header, beside the tile, a row per stat of the current level (level 1's while
it is first constructed), only when the level has it, 28 tall (`STAT_HEIGHT`): its mark (24 px,
**Icons**, or the resource's icon), its label (`InfoDetail`, at least 112 wide), a bar, and its value
right-aligned in 172 px (`STAT_VALUE`): the value and, where the next level changes it, a yellow
`chevron` and the next value in yellow (`InfoNext`), then what follows it ("/h", "s"). Once built and
below its top level the next level's value shows; while first built, level 1's alone. A **bar** is a
slanted trough (the trough's color, a 3 px ink border, slanted -14 degrees, 18 tall) whose fill, in
the one stat green (`STAT_FILL`, `6FE06A`, the mock-up's), is the value's share of the stat's value at
the type's top level, and the next level's gain after it a yellow segment crossed by 3 px ink bands
every 8 px at 45 degrees (`HAZARD_INK`, `HAZARD_PERIOD`); at the top level the fill alone. A value
above none shows a fill at least 8 px wide, and a gain a segment at least 8 px wide (`STAT_MIN`), so a
value low against its top level (the Command Center's level 1 stores, 1,000 of 640,000) still shows;
the two never pass the trough's end, the fill giving way to the gain there. The marks
and the bars are one triangle array over the panel (`StatArt`), redrawn when the rows are laid out or
what it draws changes (`_refresh_stats` keeps the rows shown and each one's bar, fill, gain and
chevron, `_stat_drawn`; a mark's kind redraws through `set_icon`): not on a busy building's tick.

| Row | Mark | Bar | From |
| --- | --- | --- | --- |
| Hull | `hull` | yes | `hp` |
| Produces | the resource's icon | yes | `produces`, a row per resource above 0, the value "/h" |
| Stores | the resource's icon | yes | `storage`, a row per resource above 0 |
| Drones | `drones` | no | `builders` above 0 |
| Capacity | `army` (the Foundry's `swarm`) | yes | `capacity` (the Hangar's, the Foundry's, the Beacon's) |
| Reinforcements | `army` | no | the Beacon's while it holds units others gave: their housing of its room, "36 / 40" (`DonationRules.capacity`), and under the rows each type's picture, 44 px, and how many |
| These units also defend your base | `shield` | no | the Beacon's, with Reinforcements (`Hud.ALSO_DEFEND`): the words alone |
| Housed | `army` | no | the Hangar (`catalog.housing_type`): `housing_used()` / `housing_capacity()` |
| Housing | `army` | no | a training facility (`catalog.units_of_producer`): the same; with no Hangar the row is `NO_HANGAR`'s words alone, as the training header says |
| Stock | `swarm` | no | the Nanite Foundry: `stock_total()` / `foundry_capacity()` |
| Damage | `damage` | yes | `damage` |
| Range | `range` | yes | `range_cells` |
| Fires every | `rate` | no | `fire_ms` in seconds: shorter is better, so a bar would read backward |
| Targets | `targets` | no | `catalog.targets_of(type)`: "Ground", "Air", "Air and ground" |
| Hidden from attackers | `hidden` | no | `catalog.is_hidden(type)`: the words alone |

A stat without a bar is one with no level scale to measure it against: the army's housing and the
stock read a state against its own capacity, the drones are one at every level, the fire interval
is better lower, and the targets and the hiding are words. The rows are made as the stats first
grow that many and reused. `info_detail()` keeps each row in words, one a line: "Hull 600 → 800",
"Produces 1,800 → 3,000 Metal/h", "Stores 1,500 Metal", "Houses 1 drone", "Capacity 20", "Army housed
12 / 20", "Housing 12 / 280" (or `NO_HANGAR`), "Stock 2 / 6", "Damage 12 → 14", "Range 7", "Fires every
0.8 s", "Targets ground", "Hidden from attackers".

**Actions**, along the bottom, 72 tall, 14 apart:

- **Upgrade**, the yellow commit button with its band (`UpgradeButton`, a 5 px border, an 8 px
  shadow, slanted -8 degrees), as wide as the row leaves it: "UPGRADE" (Bangers 34, `UpgradeWord`),
  then the next level's cost, each amount (Lilita One 24 in ink, `UpgradeCost`) after its resource's
  icon, then the `clock` mark (paper) and the time, all on the button, on one line in the first of
  `UPGRADE_FITS` that fits it (full numbers at 24 with 24 px icons, at 20 with 20 px, then the compact
  numbers), else "UPGRADE" over the rest (the three-cost upgrades of the producers, whose row also
  holds Train). A cost the base cannot pay has its number in the shortfall red. Pressing it emits
  `upgrade_pressed`.
  - **Short of resources only**, it keeps its yellow (`UpgradeShort`, whose disabled face is its
    normal one) with its numbers red, disabled; a tap buzzes, as a refused build card's does.
  - **Refused for another reason** (the Command Center level the next level needs, no free drone):
    the same layout on the trough's fill, its words in paper, disabled, and the reason on an
    alert-red strip in place of the clock and the time, as a build card gives its reason: "Needs CC
    5", "No free drone", else `error_text`. A tap buzzes.
  - **Busy** (constructed or upgraded): in its place the meters' slanted trough (`MeterTrough`, 52
    tall, 10 in from the row's top and bottom, `BUSY_INSET`) with the yellow stripes of the share of
    the level's `build_seconds` gone (`Fill`, **Army panel**, "Progress fills"), the ink border
    again over them, and over it "Under construction: 10s left" or "Upgrading to Lv N: 1m 00s left"
    (`ProgressText`, 20 px, paper with 2.5 px of ink).
  - **At the top level**, no button: a paper chip, "MAX LEVEL" (Bangers 30 in ink on `MaxLevelChip`,
    a 4 px border, a 5 px shadow), at the row's left.
- **Train**, **Make** or **Research**, a cyan confirm button (`ConfirmButton`, at least 150×72), for
  a finished producer (a type `catalog.units_of_producer` names, at level 1 or more), the finished
  Foundry (`catalog.foundry_type`) or the finished research building (`catalog.research_type`):
  pressing it opens the army panel on that page in the info panel's place (**Army panel**).
- **Move**, a paper secondary button (`BarButton`, at least 120×72): a building moves by dragging it
  once selected (`input-camera.md`), so Move says so in an information toast, "Drag the building to
  move it".

The panel's words are rebuilt only when the building, its level, its target, its seconds left, the
state, its revision, the army's housing or the stock changed (**Refresh**); the upgrade's check runs
on every refresh and changes the button only when its result or a shortfall did.

## Army panel

The training, making and research pages, **docked exactly as the build panel is** and in its place:
a `PanelContainer` outside the root in the build panel's shape (`BuildPanel`: the panel's fill,
opaque, the 6 px ink line along its top, the halftone), the screen's full width at its bottom edge,
its content padded into the safe area (`apply_safe_area`), the same slide (`_slide`, **Build panel**)
with `ui_open` and `ui_close`, its height the build panel's (336 at 720p), more if its content needs
it. It owns the bottom edge as the build panel does: **Build, Train and Expedition are hidden while
it is open** (`_open_army`) and come back on every way it closes (`_close_army`: its close button, a
deselection, another building selected, placing begun, which keeps Build hidden till it ends). It has
two ways in, the info panel's Train, Make or Research (below) and the Train button (**Train panel**);
`_open_army(page, id)` slides it up and `_show_army(page, id)` sets what it shows for building `id`,
which the Train panel calls again to change tab or building with the panel up. It
stops every touch on it; its layout containers take none. Hidden while closed.

**Header**, across the top, 20 px in from the left: the building's name in the info panel's style
(Bangers 36, yellow, turned -2 degrees, `InfoName`), its level on the paper chip ("LV 4",
`LevelChip`); on the training page the army's housing as a top bar meter in small (below); at the
right the close button (`CloseButton`, `add_cross`), which slides the panel down and shows the
building's info panel again, still selected. `army_title()` reads them as "Name   Lv N".

The housing meter (`_refresh_housing`, rebuilt with the panel after every `BaseState.changed`),
220×32 (`HOUSING_SIZE`): the army's housing icon (`HudIcon` "army"), a sticker 40 across standing over
the left end of a slanted trough (`MeterTrough`), the army's orange in the meters' stripes
grown across it by `housing_used()` over `housing_capacity()`, the ink border again over it
(`MeterFrame`), and "12 / 280" (`Format.amount`) right-aligned on it in `HousingText` (19 px, paper
with 2.5 px of ink); when the Hangars are full, the meters' full state, a yellow line inside the
trough and the digits in yellow (its shader and digits are kept with the meters' under `HOUSING_KEY`,
so `_set_full` sets it as theirs). With no Hangar (capacity 0) the meter hides and the line reads
"No Hangar: build one to house units" (`NO_HANGAR`) in the dim style (`CardCount`).

**Body**: on the left the page's cards, in a strip that scrolls sideways (`card_strip`, the build
panel's: no scroll bar, the cards 18 apart, the fade into the panel at a cut edge, `StripFade`); on
the right, behind a 4 px ink line (`QUEUE_DIVIDER`), the **queue column**, 400 px wide
(`QUEUE_WIDTH`). One strip per page (`_train_strip`, `_make_strip`, `_research_strip`), the one shown
scrolled back to its start when the panel opens.

**Cards.** Every unit and ability card is a **build card**, made by the same builder
(`_build_card`, **Build panel**, **Cards**): 204×224, paper, turned one way or the other, the header
block in its color with its band and halftone (a unit's its producer's category's, the army
orange; an ability's the Foundry's nanite green, the `abilities` variations), the unit's picture
filling the block (`ModelPreview.unit_key` at its researched level's tier, `UnitModels.tier_of`,
cropped as a building's) or an ability's emblem filling the same room, as large as a unit's picture,
10 px lower and 14 shorter (`ABILITY_PICTURE_DROP`, `ABILITY_PICTURE_INSET`: the picture holds its
edge and some room round it, so it reaches the block's top no further than a unit's) (**Icons**), the name on its slanted ink strip, the cost row under the same fit rule (`_show_cost`,
`COST_FITS`), and one line for the time after the paper `clock`, and on a training card the unit's
housing after the army's icon, in `InkCardTime` (17 px, ink dim). Added to a build card's parts: the
level on a paper chip at the top left ("LV 1", `LevelText` on a slanted paper strip with a 3 px ink
border and a 4 px shadow, drawn by the card's `BuildArt`), and the count in the yellow starburst at
the top right ("×12", the units housed or the abilities in stock), hidden at none. A card the
building cannot serve yet is **locked**: the locked look (gray, the picture or emblem grayed) with
the yellow lock strip saying what it needs, the last word of that building's name and its level
("ACADEMY 2", "LAB 2", "FOUNDRY 3"). Any other reason the card cannot be used now is on the alert-red
strip in its last line's place, as a build card gives its reason; such a card still takes a tap,
which toasts the refusal. Cards `PASS`, their content IGNORE, and they sink with their content when
pressed; a disabled card buzzes when let go (`_on_card_input`).

**The queue column**: a heading, "QUEUE" in Bangers 27 (`QueueHeading`) and the count in yellow
(`QueueCount`), over a vertical scroll of the entries, oldest first (`queue_of`, `making_queue_of`),
with no scroll bar: where more entries lie above or below, the column fades into the panel over
its last 40 px there (`StripFade`, `vertical`, `QUEUE_FADE`), the panel's halftone carried on over
it, as a card strip does at its ends; "Nothing queued" (`CardCount`) when there are
none. Each entry is a paper card (`QueueCard`: a 3 px ink border, a 4 px shadow) holding a picture's
tile (the info panel's tile in small, `tile_variation`: the block in the unit's color, turned, the
**unit's or ability's own picture**: a unit's `ModelPreview` picture at its tier, an ability's emblem),
its name and its cancel: a red slanted square 40 across with the paper cross in a 56×56 touch target
(`QueueCancel`, `QueueCancelBox`, `CANCEL_SIZE`). The entry in progress is drawn large: a 76 px tile,
its name in Bangers 24 in ink (`QueueHeadName`), a thick progress meter (a 26 px slanted trough, the
meters' stripes in the army's orange or the Foundry's green of the share of its time gone, the ink
border again over them) and under it its state (`QueueHeadTime`, 17 px): its time left, "12s left"
(`training_seconds_left`), "Waiting for room" (`training_status` `waiting`) or "Paused" (`paused`, its
producer upgrading). The waiting ones are compact, 60 tall, a 44 px tile and the name (`QueueName`, 19
px in ink). A tap on an entry's cancel emits `cancel_training_pressed(id, unit)`; `main.gd` cancels
the newest queued unit of that type (`PlacementController.cancel_training`, which need not be the
entry tapped) and toasts "Refunded". The card itself takes no touch, so a drag on it scrolls the
column. Entries are made as the queue first grows that long and kept; after that a rebuild only sets
text and pictures, each picture only when its key changed, and nothing is allocated per frame
(**Refresh**).

**Progress fills.** The top bar's meters, the housing meter, the queue's head (and the research's),
and the info panel's busy building's meter share one piece, `Hud.Fill`: a `Control` (`clip`, whose
width is the fill's, for the harness; it clips nothing) over a `TextureRect` of the meters' stripe mask
drawn through `meter.gdshader` (the two colors, the drift, the glint, the cut to the track's slanted
sides and the fill's ink end; **Top bar**), in its color and that color's lighter tint
(`_tint_meter`). Its sides lean as its trough does (-14 degrees), so the stripes reach a little past
either end of the track (`pad`) for the shader to cut. Setting its fraction sizes `clip` and sets the
shader's `fill_width`, and only when the width in pixels changed; nothing is built. Its shader is kept
with the meters' (`_meter_shaders`).

**Training page.** A card per unit the producer's type trains, in `units.json` order
(`catalog.unit_types()`; a card per unit is built up front and the page shows its producer's): the
level chip (`unit_level`), the count housed (`army_count`), the train cost at the unit's level and its
`train_seconds`, and its housing. A unit the producer's finished level does not train yet
(`unit_producer_level`) is locked, and disabled; `train_card_info(unit)` reads its reason in words,
"Needs Cadet Academy 2", or else its housing, "Housing N"; `train_card_chip(unit)` its count, "Housed
N". A card `check_train` refuses says why on its strip: "Hangars full" (`not_enough_housing`; "No
Hangar" with none), "Need N more" (`insufficient_resources`, the first resource short), else
`error_text`. Tapping a card emits `train_pressed(id, unit)`; `main.gd` queues one through
`PlacementController.train` and toasts the error when it fails.

**Making page.** The Foundry's: a card per ability in `catalog.ability_types()` order, its level
(`ability_level`), its stock as the count (`stock`), the make cost at the ability's level and its
make time (`ability_make_seconds`). An ability the Foundry's finished level does not make yet
(`ability_requires_foundry`) is locked, and disabled; `make_card_info(ability)` reads its stock, "In
stock N", or its reason, "Needs Nanite Foundry L". Refused for now: "Stock full"
(`not_enough_stock_room`) or "Need N more". Tapping a card emits `make_pressed(id, ability)`;
`main.gd` queues one through `PlacementController.make` and toasts the error when it fails. The
queue column holds the queued abilities (`making_queue_of`), each with its emblem, the head's state
from `making_status` and `making_seconds_left` ("Waiting for room": the stock is full); a cancel
emits `cancel_making_pressed(id, ability)`, which cancels the newest of that ability
(`PlacementController.cancel_making`) and toasts "Refunded".

**Research page.** The cards: one per unit the base has unlocked (`is_unit_unlocked`), in
`units.json` order, then every ability in `catalog.ability_types()` order: the level chip, the next
level's research cost and time (`research_cost`, `research_seconds`), no count. At the top level, no
cost and "Max level" on the dark strip (`DARK_STRIP`); the one researching, "Researching" on the dark
strip; a next level whose lab level the lab lacks, locked ("LAB 2"), and an ability no Foundry makes
yet, locked ("FOUNDRY 3"), both still taking a tap; refused for now, "Lab busy" (another research
runs) or "Need N more" on the alert strip. `research_card_lines(unit)` and
`research_ability_card_lines(ability)` read the level, "Level N", and the last line in words: "Needs
Lab L", "Needs Foundry L", "Researching" or "Max level". Tapping a unit's card emits
`research_pressed(unit)`, an ability's `research_ability_pressed(ability)`; `main.gd` starts the
research through `PlacementController.research` or `research_ability` or toasts why not, in
`research_error_text` (**Messages**). The queue column reads "RESEARCH" and holds the research running
as its large entry, without a cancel (there is nothing to cancel): its picture or emblem, "Ranger LV
2", the thick meter in the accent of the share of the level's `research_seconds` gone, and the time
left (`research_seconds_left`); "Nothing researching" with none. `research_line()` reads it in words,
"Researching Ranger to Lv 2: 30s left" (`research_unit`, `research_ability`; a unit's and an
ability's share the one slot).

## Battle log

`BattleLog` (`battle_log.gd`, a `PanelContainer`): the battles kept, newest first, and their replays.
It is **docked as the build panel is** and in its place: the same shape (`BuildPanel`), slide, height
and safe area padding, the bottom edge its own while it is open. The Log button opens it, letting a
selected building go first (`close_pressed`, as Build does); its close button, a building selected in
the world and placing close it (`_slide_log`). Nothing closes it as a replay starts: the battle hides
the whole HUD, so leaving the replay comes back to the log as it was.

**Header.** "BATTLE LOG" in the info panel's name's style (`InfoName`, Bangers 36, yellow, turned -2
degrees) and the close button.

**Cards.** A strip that scrolls sideways (`Hud.card_strip`: no scroll bar, 18 apart, the fade at a cut
edge), a card per battle, 288×224 (`CARD_SIZE`: four fit whole across 1,280), paper with a 4 px ink
border and a 7 px shadow, turned one way or the other with its content as the build cards are
(`LogCard0`, `LogCard1`). From the top:

- a header block 72 tall in the raid orange with its band and halftone, or in the players' green
  (`TargetSheet.PLAYER_COLOR`, `PlayerLogCard0` and `1`) for an attack on another player, or in the shield's
  blue (`SHIELD`, `DefenseLogCard0` and `1`) for a defense against one's: the attacker's three stars at 46 px, won
  in their yellow, the rest in the result's dim violet (`BattleHud.UNWON`), and at the right the
  destruction, "63%", over "destroyed";
- the name of what was attacked, or of who attacked, on an ink strip across the block's foot (`InkCardName`, cut with an
  ellipsis past 228 px);
- who that is, "Rival colony · CC 9", at the left and how long ago at the right (`InkCardTime`):
  `Format.ago`, "Just now", "5m ago", "3h ago", "2d ago";
- the loot, each resource taken after its emblem at 24 px, compact (`Format.compact`,
  `InkCardCostSmall`), or "No loot"; a defense's as what was lost, "-28K", and the reinforcements that fell after the `army` mark, "-12" (`BattleLogRow.units_lost`), or, with
  neither lost, "Nothing lost". Where the row would pass
  the card's sides the emblems go to 20 px, then the figures to 17 (`LOOT_FITS`, `LogLootSmall`), which holds three of
  "-999.9K", and last the emblems to 16, for three of the widest there are, "-999.9M"; with the reinforcements a fourth beside
  three wide ones, the amounts lose their tenths, "-889K";
- **Replay**, cyan, 56 tall and the card's width. A battle that cannot be replayed keeps the button,
  disabled and 124 wide, with the reason beside it in two lines on an alert red strip; a tap on it
  buzzes, as on a refused build card.
- **Revenge**, on a defense that can be avenged (`RevengeRules.check`): beside Replay, which is 124 wide then, 9 px apart
  and as tall, in the raid orange with Expedition's outlined word (`RevengeButton`). While its raider is looked at it reads
  "LOADING", disabled (`set_looking(attack_id)`). Avenged, the card has "REVENGE USED" in ink on a yellow strip in its place; once
  its time is up, or on a defense against a revenge, Replay has the width again. Where the battle is too old to replay
  as well, Revenge stands beside the grayed Replay; once there is no Revenge, avenged or not, the reason stands there and
  never "REVENGE USED", since the grayed button is what needs explaining.

The marks and strips of a card are one triangle array (`TargetSheet.Art`). With no battle the strip
gives way to "NO BATTLES YET" and "Your attacks and defenses will show up here".

**Rows.** The panel shows `BattleLogRow`s (`battle_log_row.gd`) and does not know what made them:
plain values, `title`, `subtitle`, `stars`, `destruction`, `loot` by resource, `units` (how many reinforcements a defense lost), `at` (unix seconds),
`replayable` and the `reason` when it is not, `kind` (`RAID`, `ATTACK` or `DEFENSE`), and `index`, the raid's place in `BaseState.raids`, or
`attack_id`, a battle's with another player, with `opponent`, their user id; and `revenge` (`NONE`, `OPEN` or `TAKEN`) with
`revenge_until`, when an open one is over.
`show_rows(rows, now)` builds the cards and `tick(now)` moves the "ago" words; a Replay emits
`replay_pressed(row)` with the row it was given, a Revenge `revenge_pressed(row)`. Two providers make rows, and `BattleLogRow.merged` puts
them in one list, newest first.

`BattleLogRow.of_battles(catalog, battles, battle_rules, now)` gives this player's battles with others, from the server's log
(`OnlineClient.battle_log`, handed over by `Hud.set_online_battles` when `log_changed`): the opponent's
name, "Attack · +30 points" for an attack, "Defense · -20 points" or "Revenge · +30 points" for either side of one, and what came home, the league's bonus in the loot,
or what a defense lost. Its Replay asks the server for the battle and reads "LOADING",
disabled, until it comes (`set_fetching(attack_id)`); then the replay opens on the player's planet, if
the log is still open and no battle is on, and a failure is toasted. A row carries the stamp of the rules
its battle was fought by, so one of older rules, or with no stamp, has its Replay refused on the card as
an old raid's is; `main` compares the stamps again on what it fetched.

`BattleLogRow.of_raids(catalog, raids, battle_rules, expedition_rules)` gives the base's kept raids:
an expedition's is titled with its colony's name (`RaidTargets.colony_name` of the battle's seed; a
name the map had stepped on, because two colonies of one scan drew the same, shows unstepped) and
its outpost's Command Center, worked out from the inputs the raid kept; a raid with no field reads
"Enemy base". A raid is replayable when it is current (`BattleLogRow.is_current`): the string it carries
is the one today's rules give for a raid of its kind (`Hud.battle_rules` and `expedition_rules`, which
`main.gd` works out once; `battle.md`, **The rules' stamp**). Else its reason is "Older game
version", a raid with no stamp included.

The rows are built when the log opens and again only when the raids changed (`_refresh_log`: another
base, another count, another newest raid or time, another list from the server) or a revenge's time is up, never per frame; the second's tick only sets an
"ago" that reads differently. `main.gd` connects `Hud.replay_pressed` to `_on_replay_pressed`, which
decides again from the kept raid itself, not from its card: it must be current, its setup one the sim
takes (`BaseState.raid_setup`) and its record whole, as raids load unchecked. It opens in the battle
view's replay mode (`battle-view.md`, **Replays**); one that cannot is toasted, "Replay unavailable".

**Revenge pressed** (`main._on_revenge_pressed`): the raider is scouted for it first. Refused, a toast says why ("Player
is shielded", **Online words**) and the revenge is left. Else the system map opens on their planet, which stands among
the players offered, in the place of one of them where the map would have more than three
(`main._show_players`), and selects it (`open(state, quick, wanted)`); the sheet, its scout and Attack go on as for any
player, the attack beginning as the revenge. Leaving the map comes back to the log, and ends it. An answer that comes
once the player has closed the log or gone elsewhere opens nothing.

## Defense report

`DefenseReport` (`defense_report.gd`): what happened to the base while the player was away, a floating panel
640 wide in the middle of the safe area over the dimmed screen (`BattleHud.BACKDROP`; the dimmer is a
`STOP`, so nothing under it is touched). From the top: "WHILE YOU WERE AWAY" in the panels' name style
(`InfoName`); "Your base was attacked twice" (`BattleHeading`); what this base lost in all (`lost`,
`online.md`, **Raids while a player is away**; a log card gives what the raider took, by the server's reckoning), a chip a resource as a
battle's result has them (`BattleLootChip`, its emblem at 34 px and "-44,473"), and under them, when some fell, "Reinforcements lost: 12"
(`UNITS_LOST`), the rows' `reinforcements` added up, on a chip of the same kind after the `army` mark; or, with neither
lost, "Nothing lost"; the
league points moved on a yellow strip (`ReplayNote`); while a shield stands, "Shield: 9h 27m" after
its mark on a paper strip (`ShieldNote`), counted down each second; then Close (paper) and Battle log
(cyan), 72 tall, which opens the log in its place.

`Hud.set_defenses(rows)` gives it the defenses to tell of (`OnlineClient.untold_defenses`), all of them together. It shows
at the first refresh with the base in view, no panel, placing or selected building, and no battle or map
(`_show_report`), so it covers nothing; it is one of the base's own parts, so a map that comes back after a battle hides it and
it is there again when the map closes; `defenses_shown(rows)` then says which the player
has been told of. It waits behind the league and the alliance too. A row with a part it cannot read (`DefenseReport.readable`) is neither shown nor told. Queries: `Hud.report()`, whose own are `card()`, `lines()`, `log_button()` and `close_button()`.

## League

`LeaguePanel` (`league_panel.gd`): a floating panel, 1080×620 (`SIZE`), in the middle of the safe area over the dimmed screen,
which stops every touch, as the defense report does. The League button opens it, the cross closes it.

**The player's standing**, at the left, 300 wide, from their card (`Hud.set_league`, `OnlineClient.player`): "LEAGUE"; the
league's badge (60 across, `MARK`, the large build) and its name in yellow (`InfoName`); their points (`BattleFigure`); a slanted meter filled in yellow
(`LeagueFill`) from where this league starts to where the next one does, and "100 points to Prospector" under it, or
"Highest league" and no meter; "WIN BONUS", what a won attack already pays in this one, "Up to 2% of your storage
capacity", and what the next one would, "Prospector league: up to 3%",
nothing in the highest; and their place, "RANK 30".

**The board**, at the right (`LeagueRules.board`, `online.md`, **The league's board**): the tabs **Top** and **My rank**, and
a row a player in a list that scrolls by a drag, 46 tall: their place, name (cut with an ellipsis), Command Center, league
(its badge, 28 across, `ROW_MARK`, and its name) and points, in the body face on the trough's fill (`LeagueRow`), the player's own in ink on yellow (`LeagueOwnRow`). Top
opens at its first row, My rank with the player's in the middle; a newer board leaves the list where the player has
scrolled it. In the rows' place (`Shown`):

| State | What |
| --- | --- |
| `LOADING` | "LOADING...", when there is no board yet; an earlier one shows until the new one comes |
| `FAILED` | "COULDN'T LOAD THE LEAGUE", why (**Online words**), and Retry (cyan, 72 tall). With no session that is at once. It asks again by itself when there is one (`main._ask_for_board`). |
| `UNRANKED` | "REACH COMMAND CENTER 3 TO GET RANKED", on My rank for a player below `matchmaking.min_cc`; on Top the standing says it in the place's line, so it is there once |

Opening it and Retry emit `league_asked`, which asks for a board; `show_board(board)` and `show_failed(why)` answer. After a time
away it waits for the raids that are due and says nothing of them. It is one of the base's own parts, so a map or a
battle that opens hides it. The rows are built when a board comes or a tab is chosen, never per frame. Queries:
`Hud.league_button()`, `Hud.league_badge()`, the button's, and `Hud.league()`, whose own are `card()`, `shown()`, `standing()`, `next_bonus()`, `place_line()`, `message()`, `badge()`, `row_texts()`, `row_badges()`, `own_row()`,
`list()`, `tab_button(tab)`, `retry_button()` and `close_button()`.

## Alliance

`AlliancePanel` (`alliance_panel.gd`): a floating panel of the league's size and place over the dimmed screen, which stops
every touch. At its left, 300 wide, the alliance it is about: its emblem, name, points, members of how many, "Open to everyone" or
"Request only", its wars once it has fought one ("Wars: 12 won, 8 lost, 2 drawn"), and description (which scrolls when it is long), with what the player can do about it at the foot, for its leader Settings over Leave; for a player in none,
two lines that say so, and that a Beacon is needed while there is none. At its right the tabs and one page (`Page`):

| Page | For | What |
| --- | --- | --- |
| Find | in none | A field and Search; the alliances of that name, or all, a row each: emblem, name, members, "Open", "Request only", "Full" or "Requested", and points. The next page is asked for as the list nears its end. |
| Requests | in none | Those the player has asked to join, their number on the tab. |
| Create | in none | The form: name, description, emblem (a button each for its symbol and its color), the join type ("Open" or "Request only"), the cost, and Create. |
| Members | a member | The roster: role, name, Command Center, points; the player's own row in yellow. A row with something to be done to it has a chevron and opens it under itself: Promote, Demote, Make leader, Kick. |
| War | a member | The alliance's war (**War**, below). |
| Chat | a member | The alliance's room (**Chat**, below), its unread lines' number on the tab. The panel opens here when there are any, or a request the player can donate to. |
| Requests | an officer, the leader | Those who ask, their number on the tab, each with Decline and Accept. |
| Settings | the leader | The description and the join type, and Save. Opened by a button at the left, over Leave (250×56), and not by a tab: the row has 708 px, which the tabs with their longest counts fill. |
| (a row's alliance) | in none | Its members, with Back in the tabs' place; at the left Join, Request to join, or Cancel request, or why it cannot be. |

- **What may be done to whom** is asked of the rules themselves on the alliance as shown (`AllianceRules.set_role`, `kick`:
  `_may`), so the panel has no rule of its own. Make leader, Kick and Leave ask first, the last two saying, by the alliance's join type,
  whether whoever is out can rejoin or has to request it again; Leave says when it disbands the
  alliance, and to a leader who is not alone that an officer has to be made leader first, with nothing to confirm. A question goes away by itself when what it is
  about can no more be done, or the role, the company or, for Kick and Leave, the join type it was asked in is another; the join type is the view's or the standing's, whichever came last.
- **One thing at a time.** The button pressed reads "JOINING...", "ACCEPTING..." and so on and it and every other that does
  something are disabled until the client says that it is done or not; then the panel is what the client's state says,
  whatever the answer was. A refusal, or no answer, is a toast in words. What others change meanwhile is looked at once it is
  over (`AllianceLink._is_behind`), since the answer may be older: one that was lost is given again as it was.
- **It follows by itself.** `set_standing` turns it to the player's alliance when they are taken in and back to Find
  when they are out, and takes away the tabs a lost role had. Lists are built only when what they show has changed
  (`AllianceList.show_items`), and one that only grew keeps its rows. The points and the number of members are the roster's
  beside them, which is newer than the standing.
- **A list** that has nothing to show says why in its place (`AllianceList.Shown`): "LOADING...", empty, or failed with the
  reason and Retry, no session among the reasons; it goes on by itself when there is one again. What is known already shows
  while it is asked for again, an empty list too, and a failure stays until something is asked for anew. Of two searches only the
  last one's answer is shown, and no further page of the first (`AllianceLink._on_searched`); a page the client has no more of is told
  to the panel as such, and holds nothing up. While the sync has stopped the
  whole panel is that one line, as nothing known is this base's.

**Typing** (`AllianceForm`; the search field). `LineEdit` and `TextEdit` on paper in an ink border, cyan while typed in, 22 px. The
name is checked as it is typed by `AllianceRules.check_name` and the description by `check_description`, each with its
length of the most; a line break becomes a space. Create and Save are disabled with the reason beside them, and while something is being done. The fields are in the panel's upper half, and
while one is typed in on a device with a virtual keyboard the panel reads its height each frame and moves up as far as the field needs (`lift`); a touch beside the fields ends the typing.

**Chat** (`ChatPage`, `chat_page.gd`): the room as the client holds it (`online.md`, **The chat, as the client carries it**), oldest at
the top, over a field and Send.

- **A line** is a card 560 wide: who, how long ago (`Format.ago`) and what they said; the player's own at the right on yellow. On its
  way it is dim; one that failed has the reason and Delete and Retry. What the server says is one quiet sentence in the middle,
  made of its kind and what it names (`OnlineText.chat_line`); a kind without words there is left out. A request for units is a card (**Units**). `_build_row` is where a kind becomes a row.
- **Rows** are built for lines that come and for one whose state changes, and no other is touched. A room opens with its newest 15
  (`CHUNK`), and 15 older ones are built in each frame after, under the list's top, until all are there; none is ever built for a scroll.
- **Its place.** The list opens at its foot and stays there as lines come. Scrolled up, the row at its top stays where it is, and "NEW MESSAGES" at
  the right, once somebody else's line has come, leads down. While a finger is on the list, or its throw still moves it (`_is_held`), nothing
  here writes the scroll, which would end the drag: a line that comes is added at the foot, which moves nothing, and older rows to be built and the oldest to go
  wait until the list rests. The chip, Send and opening the tab take the list back, its throw ended (`_take_back`), and stay at the foot. `_process` runs while there are rows to build and for the four frames a change is laid out in; at any other time nothing does.
- **Read.** At its foot and in view, the lines are read (`OnlineChat.mark_read`), those that come meanwhile too.
- **Typing.** `ChatRules.check_text` as it is typed, its reason over the field and Send disabled; within 40 letters of the most, their count. Return and Send
  say the line, and the field stays typed in. With no room or no session a line can be sent all the same: it waits, or fails and says why. With a
  phone's keyboard up the panel moves so far that the field stands over it, with the newest lines over the field.
- **In the lines' place**: "JOINING CHAT...", "NO MESSAGES YET", or why there is no session, with Retry. With lines there, the
  same stands over the field instead. Out of the alliance the tab goes, with what was typed.

With a hundred lines waiting unsaid no more is taken, and a toast says "Too many unsent messages". A count above 99 reads "99+", on the button and the tab (`Format.badge`).

A full room of the longest lines opens in 5 to 6 ms; the frames after, until all hundred rows are there, take 16 at most, on the development Mac. They are 600 nodes and 8 draw calls.

**War** (`WarPage`, `war_page.gd`): how the alliance stands with wars, in the shape of `OnlineShapes.WAR_STATE`, which is all it knows. By its phase:

| Phase | What shows |
| --- | --- |
| none | To the leader and officers the sizes there are, those with too few members disabled and the largest of the rest chosen, and Start war, which asks first; under the smallest size how many members it takes. To a member that there is none and who can start one. |
| searching | The size, and Cancel for the leader and officers. |
| prep, battle, counting | Over the lists both sides, name, emblem and, from the battle on, stars and destruction (of the whole side, to a decimal, as it breaks a tie), and between them the phase, the time left and the attacks the player has left, or that they are not in this war. |
| ended | The same with the result on a strip in the look of a battle's (yellow, red, paper) and the player's reward on chips. New war, for the leader and officers, opens the sizes, or how many members it takes, with Back to the war there is. |

- **The lists**, by three buttons: Enemies, the best result against each base and Scout, Attack or a disabled "Attacked"; Our team, the attacks each has used and the
  stars they earned, the player's own in yellow; Defenses, once there are any, with their number: who, the result, how long ago, and Replay, or the Battle log's "Older game / version" on its red strip when other rules fought it, or nothing in its place when nobody was deployed.
  They are `AllianceList` rows on the league's rows' boxes, built only when what they show changes, and turned to from their top. A second moves the countdown and the "ago" words alone.
- A base being looked at (`set_looking`) and a defense being fetched (`set_fetching`) read "LOADING..." on their buttons.
- **The way to a base and back** (`main._on_war_base_pressed`). Its button scouts it, and the system map opens on its planet, as a revenge does, in the place of one of the players on
  offer (`main._aimed`); the sheet says how the player stands to attack it (**Target sheet**). Leaving the map, a refused attack and the battle's end all lead back to this page
  (`open_war`), and Replay plays a defense over it.
- **News** (`AllianceLink`): "War found! / Battle starts in 4h 00m" for a match after a search the game knew of, "Battle Day has started", and as the base takes what a war paid,
  "War won! / +24,000 metal, +1,200 crystal" with what the stores had room for, or "Storages are full" with room for none. It waits up to 10 s for the war's end to be read (`REWARD_WAITS`) and else says "War reward". A phase whose time is up
  is read again at once and, without an answer, in each of the next few seconds (`PHASE_READS`), and an end brings a sync, which pays, without waiting for the next beat.
- Leave, Kick and Disband say one sentence more in their questions while a war is in preparation or in its battle; past
  that the war is decided by its score whoever has gone, so nothing more is said. A war's own question confirms in the yellow of a commitment, not in red.

A side of thirty is built in 7 ms on the development Mac; shown the same again, 0.2 ms.

**Units** asked for and given, in the chat (`OnlineClient.donations`; `online-rules.md`, **Donations**).

- **Request**, a paper button with the units' mark between the field and Send, asks at once and reads "SENDING..." meanwhile. Dim, a press says why
  not over the field for six seconds: "Build an Alliance Beacon first", "Your Beacon is full", or "Next request in 28m 59s", which counts down.
- **A request is a card** (`RequestCard`, `request_card.gd`) among the lines, the player's own at the right on yellow: who asks, the housing given of that asked for on a
  slanted meter, the time left, and **Donate**, or "Donated". All of it is the requests' own state (`ChatPage.show_requests`), by whose and
  of when: a line whose request is no longer among them is a closed card, dim and with a quiet word, "Filled", as far as the gifts among the lines tell, or "Closed". For 20 s (`READ_SECONDS`) one
  just told of is neither, as the requests are read when the line comes. A card is as tall whatever it shows, so one that changes moves nothing.
- **A gift** is a sentence, "LazyPanda donated 2 Rangers, a Breacher, a Jet Trooper and 3 more to MadViper": three kinds are named (`GIFT_KINDS`). To the player it says "you":
  "CosmicPilot donated 2 Siege Walkers to you", "You donated 2 Rangers to RedFox".
- **The sheet** (`GiftSheet`, `gift_sheet.gd`) lies over the panel: a cell for each type standing in the army, less what is out on an attack, on its way or in a battle, with its
  picture (`ModelPreview`), the housing one takes and a stepper of 56 px buttons; what is chosen of the room the request has left ("Housing needed 4 / 12") and of the most in one gift ("Donation limit 4 / 25"), yellow
  at the limit; Cancel and Donate. A step past either limit, or past what there is, cannot be taken. What changes meanwhile is followed: less room is said
  beside Donate, a smaller army takes what is chosen down with it, and a request that is over, its time run out too (the panel's tick), closes the sheet with a word over
  the field. While the gift is on its way ("DONATING...") the sheet stands still, as its units count as gone already. After one with no answer what is chosen stands,
  until the base is next in step and shows whether the gift was taken; only then, or with a refusal the server gave, does it go down to what there is. A refusal is said on it, or in a toast when it is closed
  by then or open for another request; a gift that was taken with its answer lost closes it once the request, or the room, shows it: "Units donated".
- **What may be done** is put together in `AllianceLink`: whether to ask in `_show_units` from the parts of the rule (`DonationRules.capacity`, `ask_at` as the client has it),
  whether to give for a request in `may_give`, which a card asks and the count of the requests to donate to, and the sheet's limits from `housing_of` and `giver_housing`: the rules have no check of any for a screen yet.
- **The requests to donate to** are counted by `AllianceLink._count_requests`, on the button's cyan burst (`Hud.set_alliance_donations`): those `may_give` allows with room left for
  the smallest unit that is here to give and may be given at once, so the count never asks for what the player does not have. A card shows Donate all the same with no such unit, and the sheet
  says why in its cells' place: "NO UNITS TO DONATE" with none here, "YOUR UNITS ARE TOO BIG" when each is too big. None without a session or once the sync has stopped. It is counted as the requests change and with each second, since a request's time running out and a unit trained are told by nobody.
- **The pill** stands over the top of the lines while there are any (`ChatPage.show_donatable`): "2 UNIT REQUESTS" on Donate's cyan, 56 px tall, its words 20. A tap brings the oldest one's card right under it
  (`_to_request`), and the next one's once that is given to; one whose line the room no longer has gets its sheet opened, as there is no card to give from. While it is there the rows begin under it
  (`_make_room`), so it never lies on the first of them for good; that room comes and goes with what is in view staying where it is, and not under a finger.

Twenty cards are 280 nodes and 67 draw calls, their first 15 built in 4 to 6 ms on the development Mac; a second's countdown on all of them takes 0.2 ms.

**The emblem** (`AllianceEmblem`): a plate in one of eight colors with one of twelve marks in paper, drawn by the icons' `Pen`
in one draw call.

**The link** (`AllianceLink`, a child of the client): hands the panel `alliance`, `alliance_requests`, the views and the search as the client's
signals come, calls the client for what the panel asks, sets the badges, hands over the chat's lines and what is said, and words the news (**Online words**): a toast for each notice
(`Hud.queue_message`), one for all who ask to join at once. The player's alliance is looked at again at each notice and, for an officer, the leader or an
open panel, at each change of how they stand, which is how the badge knows who asks; one who takes a request back tells nobody, so the count can be behind until the next look.

Fifty members with the longest names add about 500 nodes and 73 draw calls, built in 17 to 34 ms on the development Mac; shown the same again, 0.1 ms.
Queries: `Hud.alliance_button()`, `alliance_badge()`, `alliance_donate_badge()` and `alliance()`, whose own are `card()`, `page()`, `tab_button(page)`, `list(page)`, `form(page)`, `chat()`, `war()` (the `WarPage`: `list()`, `list_button(show)`, `size_button(size)`, `start_button()`, `back_button()`, `cancel_button()`, `new_button()`, `row_button(key)`, `lines()`), `gift()`,
`search_field()`, `search_button()`, `back_button()`, `close_button()`, `join_button()`, `leave_button()`, `note()`,
`confirm_words()`, `confirm_button()`, `decline_button()`, `waiting()` and `is_working()`; the chat's `pill()` among its own.

## Train panel

The Train button opens the army panel as the **Train panel**: one panel for every producer's training
and the Foundry's making. Its content is the army panel's own, the same nodes built by the same code
from the same state (`_show_army`, `_refresh_training`, `_refresh_making`, the queue column): a unit
trained, a cancel, a unit finishing or a resource spent shows in whichever way the panel was opened,
since only one bottom panel is ever open and both ways show the one. Every command still goes through
the signals the building's panel emits (`train_pressed`, `cancel_training_pressed`, `make_pressed`,
`cancel_making_pressed`) with the id of the building the panel acts on.

**Header.** In place of the building's name and level (`_set_door`): a tab per type in
`_train_types`, the producing types (`catalog.units_of_producer` not empty) in `catalog.menu_order`
order, then the Foundry (`catalog.foundry_type`), each the build panel's tab (`TabButton`, 56 tall,
its display name in Bangers 27, `ui_tab`), the one shown `TabSelected`, raised cyan; then the close
button, which closes the panel and selects again what was selected when Train opened it (`_train_from`):
that building, whose info panel comes back, as the building's own panel's close goes back to its info
panel, or nothing (`select_pressed`). A tab whose type the base has
none of is **locked**: gray (`TabLocked`: `LOCKED_CARD`, its words `INK_DIM`) with the `lock` sticker,
24 across, on its top right corner (`LOCK_MARK_AT`), and the padlock stays while it is the one shown.
The housing meter moves from the header to the queue column's heading, at its right, on the
training tabs.

**Body.** Before the cards, the **chooser**: a chip per building of the tab's type, by id (184×56,
`CHOICE_SIZE`, 8 apart; paper, `ChoiceButton`, or for the building acted on cyan, `ChoiceSelected`,
not raised; `ui_tab`), each its building's level ("LV 10", `LevelText`) over its queue's state, 17 px
(`QueueHeadTime`, dim on paper; on the chosen chip's cyan in ink, `ChoiceStatus`): "Idle", "2 queued",
"Upgrading" or, with units waiting, "Upgrading · 3 queued" (the chip is as wide as that with two
digits), or `_building_word` while it is first built (its cards then locked, at level 0). Each building trains or makes in a queue of its own and the housing
is shared (`core-economy.md`), so the chooser says which queue the cards fill. Pressing a chip shows
the page on that building and **selects it in the world** (`select_pressed(id)`, which `main.gd`
connects to `placement.select`), so it is outlined as a tap would; the panel is set on the building
before the selection, so the refresh the selection makes keeps it open. Then the page's cards and the
queue column, as on the building's own panel.

**Which tab, which building.** Train opens on the tab of the producer or Foundry selected, on that
building; else on the tab last used while the game runs (not saved), else the first whose type the
base has, else the first. Opening a tab, the panel acts on the building of its type that would
finish what is queued at it soonest (`_soonest`: the least time left in its queue, the head's
`training_seconds_left` or `making_seconds_left` and the rest's whole times, plus its upgrade's
`seconds_left` while it is busy, a building still first built last, ties by id), which is selected.

**A locked tab** shows its type's cards locked, at level 0 (each "DRYDOCK 1" and so on, as a producer
too low shows them), no chooser, and in the queue column, in place of "Nothing queued", a notice on
the locked cards' yellow lock strip (`LockNotice`: a 4 px border and shadow, slanted, turned -3
degrees) with the padlock: what it needs in the build panel's words, "Needs Command Center 5" while
the Command Center allows none of the type (level 1's `requires_cc`), else "Build a Drydock"
(`_train_need`). Nothing is selected.

The Train panel reads the state as the army panel does: rebuilt after `BaseState.changed`, its
chooser's chips and the tabs' padlocks with it (`_refresh_train_door`, which counts the buildings by
type and reads each chip's queue size, copying nothing); a tick only counts the head down. A new
state (Reset base, Template base) closes the army panel, whichever way it opened (`_watch`): a locked
tab acts on no building, so the deselection the new base makes would not close it. `train_menu` checks it (`tools/harness/README.md`).

## System map

`SystemMap` (`system_map.gd`), the raid selection screen (`expeditions.md`, **The expedition flow**):
a planetary system round the player's home planet, a planet a raid target, that says who can be
raided and what they hold. It is a full-rect `Control` added by `main.gd` through `add_screen`, so it
lies on the safe area, over a 3D scene of its own, `SystemView`, which `main.gd` swaps into the main
viewport in the base's place while the map is open (`input-camera.md`, **The system view**,
**SystemCamera**); the HUD's base parts hide meanwhile (`show_base`). Hidden until the Expedition
button opens it. It reads `BaseState` and the raid targets and changes nothing: Scan, Attack and its
close are signals that `main.gd` applies through `PlacementController` (`battle-view.md`,
**Expeditions**). Its signals: `closed`, `scan_pressed`, `attack_pressed(index, field)`,
`player_attack_pressed(target_id)` and `scout_requested(target_id)` (**Players**, below),
`toast_zone_changed(zone)` and `world_swapped(system_shown)`, the scene's turn to take the base's
place or give it back.

| Part | Contents |
| --- | --- |
| Header | A row 76 tall (`HEADER_HEIGHT`), `MARGIN` in from the safe area's top, left and right: "SYSTEM" in Bangers 42 (2 px spread) in ink (`SectorTitle`) on a slanted paper slab (`SectorTitleBox`: paper, a 4 px ink border, a 5 px hard shadow, -8 degrees, the box turned -2 degrees, `TITLE_TURN`; 16 px of room at the text's sides and 4 above and below its line, so the caps sit clear of the border all round), which reads on the dark of space; then, at the right, **Scan** (`ScanButton`: `ConfirmButton`'s cyan with its band, 56 tall and at least 200 wide, its width fixed at the first open for its widest countdown, each digit tried at every digit, so the header never re-sorts as it counts down, `_fit_scan`; its text 72 px in from its left) with the `scan` sticker (34 px, 30 in from its left, sinking with the button): "SCAN" while a scan is allowed (the first always), else disabled and counting down, "SCAN  3h 00m" (`scan_seconds_left`, `Format.duration`), the mark at 55 % with the text; hidden while the sheet shows; and the close button, the cross (`CloseButton`, `Hud.add_cross`), which leaves the map the way it came. While the sheet shows the header ends left of it. The room between the title and the first button showing is the toast's while the map is open (**Messages**). |
| Status | A paper chip after the title (`SectorStatus`: a 4 px ink border, a 5 px shadow, slanted; the information mark at 26 px and Bangers 22 in ink) that says why no other players are on the map: "Offline", or why when there is more to say ("Check your device's date and time"), "Connecting...", why the sync stopped and that the game goes on ("Signed in on another device. Playing offline", `OnlineText.STOPPED`), "Reach CC 3 to attack players", "New players in 14m 55s" until the next set is due, "Finding players..." (asked for again every 30 s, `main.PLAYERS_RETRY`) (`OnlineText.no_players`; `set_status(text)`, counted down each second). It is absent while players are offered, in a build with no backend, and while the sheet shows, as Scan is. While it shows, the toast has a row of its own under the header instead of the header's room (`_place_toast`). |
| Hint | "Scan to refresh: your Command Center has grown" in Bangers 22 in ink (`SectorHintText`) on a yellow caption strip (`SectorHint`: a 4 px ink border, a 5 px shadow, slanted -8 degrees, the box turned -1 degree), under the title at the left, while the sector's snapshot is of a lower Command Center than the base's (`state.sector.cc < state.cc_level()`). |
| Planets | The scene: the home planet at the center, a planet a target at its place (**Places**, below), the backdrop behind; panned by a drag, zoomed by a pinch or the wheel about its point (`SystemCamera`). Once the camera rests on a new set's whole framing (or, after the screen is resized or turned, wherever it rests) and the labels have settled round it, the map hands the labels' rectangles and the header's band to `SystemView.fit_sky`, which places the sky's far features clear of them and of the planets as the camera then sees them and fades them in; if the camera has not come to rest on the whole framing `SKY_FIT_WAIT` (0.6 s) after the labels were first laid, they are fitted wherever it rests, and fitted again when it comes back to rest on the whole framing; the map tries the fit every frame it shows (`art-style.md`, **Planets**: the far features). |
| Labels | A label a planet, following it (below). |
| Sheet | The selected target's `TargetSheet` (**Target sheet**, below) on a `ScreenPanel` docked at the right, `SHEET_SHARE` (40 %) of the width, `MARGIN` in from the right, the safe area's full height: its panel 8 px from the safe area's top and bottom with 14/8/14/12 px inside it, or on a safe area under 700 px tall (`SHEET_TALL`) flush with 12/4/12/10, so the sheet fits whole on the harness's notched 1280×720 phone, open (its minimap 109 px) or cleared (73 px); it sits in a `ScrollContainer` (its bar hidden) that scrolls only under `SHEET_FLOOR`, 584 px of sheet (620 cleared), about a 600 px safe area, shown at its bottom so Back and Attack show. |

**The way in and out: the star map.** You do not leave the base: it dims, and the system switches on
over it like a projected map. Opening (`open(state)`, 0.8 s, `SWITCH_IN`), with p the progress from
0 (the base) to 1 (the system), on a screen 720 px tall (every size scales with the screen's height,
`MOCK_HEIGHT`): the base and its HUD stay where they are and dim under the HUD's ink, up to 0.7
(`DIM`), smoothstepped over p 0 to 0.35 (`DIM_UNTIL`); a bright line 6 px tall (`LINE`) grows from the
screen's center to its full width, ease-out cubic over p 0 to 0.32 (`LINE_GROWS`); from p 0.26
(`OPENS_AT`) over 0.6 of p (`OPENS`), ease in-out cubic, it opens symmetrically into the whole screen.
Inside the opening is the system screen, clipped, not squashed (its world, its labels and its
header), under a tint of the HUD's cyan (`ACCENT`, 0.45) and ink scanlines (2 px every 4, 0.22,
a whole number of the screen's pixels apart) that fade out, smoothstepped over p 0.45 to 0.95
(`TINT_FROM`, `TINT_UNTIL`); the opening's top and bottom edges are cyan lines 5 px thick with a soft
glow, fading over p 0.8 to 1 (`GLOW_FROM`). At p 1 nothing of it remains. It is one ColorRect over
the whole screen with `starmap.gdshader`, shown only on the way, and neither camera moves: the
system takes the base's place (`world_swapped(true)`) on the first frame, at the whole system's
framing, its labels and header placed afresh, while the base shows as a still picture of the screen's
last frame (a `SubViewport` the screen's size that draws the screen's texture once, on the GPU, freed
with the way in). Leaving (the close button, a tap on the home planet, the device's back,
`NOTIFICATION_WM_GO_BACK_REQUEST`) plays it backward (0.8 s, `SWITCH_OUT`): the base and the HUD's
base parts come back at once (`world_swapped(false)`), live under the dim, and the system is the still
picture, its header and labels hidden. On the way in, leaving turns it back where it is, the base
still the picture until the end, when the live base takes over: its idle animations jump by the
moments the picture was held (accepted). A toast up as either way starts shows once, in the picture:
the live one is held hidden (`toast_held`) until the way ends. A touch during either skips to its end
(`finish_transition`), and the whole of that touch (its press, drags and release, as a touch and as
the mouse events emulated with it) is swallowed, so it presses nothing under it: the base's HUD, the
system's header, the world. A resize of the window during either cuts it short at once, so the
picture never stretches. The device's back on the way out ends it. Back from a battle
(`open(state, true)`, `main._apply_expedition`) the map opens straight into the system under a 0.2 s
fade from ink (`QUICK_FADE`, the same overlay with its opening shut), with no star map; a leave asked
for within the fade waits for it to end and for a clean frame of the system, then runs the way out
(`close()` still ends at once). `close()` ends it at once and quietly, for Attack's battle. While the map is open the game does not quit on the device's back
(`SceneTree.quit_on_go_back`, restored on close). `instant`, a harness hook, makes the way in and out
complete at once (and the planets' build with it).

**Framing.** The whole system's framing fits the planets that are there: the home planet and every
target, each its reach across (its rings and moons, `PlanetModels.HOME_REACH`, `target_reach`), with
48 px kept under each for its far label (`FAR_LABEL_ROOM`), inside the room under the header and the
hint, 24 px in at the sides (`SystemCamera.fit`); that is the widest zoom, and the closest the home
planet filling half the screen's height (`CLOSEST_SHARE`). The pan is bounded to the planets' places.
The framing is worked out again when the targets change, the hint shows or hides, or the screen
resizes. On the development Mac the system spans 86 to 93 % of that room along its tighter side on
16:9, 20:9 and the narrow safe area.

**Labels.** One loop in the screen lays them out (`_lay_out_labels`), only in a frame the view or the
screen's size changed (`SystemCamera.revision`) or a label or the marker is still moving, and after
the camera has moved that frame (the screen's `process_priority` is 1, the camera's 0), so a label
never trails its planet through a glide or an ease; it allocates nothing but a look's column shown
again. HUD controls, IGNORE, their screen size the same at every zoom. A target's label is **far** while its planet is
under 90 px across (`NEAR_PX`): a chip in its band's color (a 3 px ink border, a 3 px shadow,
slanted) with the band's skulls (20 px) and the total loot in short, "2M" (`Format.compact`,
`BadgeText`): every target of a scan holds the same mix of resources, so one coin would say nothing.
**Near**, an ink box with a 3 px border in the band's color round three short lines: the colony's
name (`InkCardName`), "Rival colony · CC 9" (`BattleDim`, 17) with the skulls, and each resource's
coin (22 px) with its amount in short (`InfoDetail`, 19), at most about 280 px across. A cleared
target's label has the CLEARED stamp under it (the star and "CLEARED" in ink on a gold strip). The
home planet's is "HOME" over "Command Center 10" in an ink box with a violet border. Each label goes
below its planet, clear of its reach, or to its right, its left or above it, the first of those that
lies on screen under the header and the hint and left of the sheet and covers no planet and no label
placed before it (the home planet's first, then the players', then the outposts', so an
outpost's gives way to a player's); where none does it is left out. A player's label also tries the
four corners between the sides. Another planet's label keeps clear of a player's planet out to its lime
orbit (`PlanetModels.PLAYER_ORBIT`), as lying across it would seem to name it. And where all eight places cover a planet and the view is on the whole
system, takes the one that covers one least, so a player is not left without a name there; nearer in it
is left out like any other, as it would seem to name the planet it covers. The
selected planet's label hides while the sheet shows the same. Nothing on a label is under 17 px.

**Labels in motion.** A label is drawn at its planet's center as projected that frame plus an offset,
and only the offset eases, so however fast the view moves a label never lags its planet. It keeps its
side while that side still fits and changes only when it no longer does, then glides round its planet
to the new side over 0.2 s (`GLIDE_SECONDS`, an ease out, the angle the shorter way round). It shows
and hides by fading, in over 0.15 s (`FADE_IN`, growing from 85 % of its size about its planet's side,
`APPEAR_SCALE`) and out over 0.12 s (`FADE_OUT`), staying on its planet as it fades. The labels'
room (the screen under the header and the hint, left of the sheet; `label_room()`) and the planets
are hard limits: a showing label whose side crosses one changes side at once where another fits (the
glide, kept inside the room on its way, and still kept there should it start fading out on the
way) and otherwise fades out, so it never stays clipped, off screen or under the header or the
sheet. While the camera eases (a selection's framing, a relax) a label does not turn: one that loses
its side fades out once. A label rests 0.4 s after any change (`REST`: it appeared, hid, turned or,
seen, changed look) before it may change again, so no label changes twice inside that time, however
fast the view moves: one that cannot keep its side within its rest is held on it, whatever is in its
way (another label, a hard limit, the selection's giving way), drawn inside the room and so at its
edge where its planet has gone past it, until its rest is over, and then turns or fades out there; a
held label whose side is back in the room glides back onto it. A change of look waits out the rest
the same way (one unseen changes at once), and one that hid stays hidden through its rest. The loop
runs on while any label rests or is held, so none is left held once the view stops. A hidden label
appears only
where it will stay a while: its place 6 px clear of other labels (`ROOM_MARGIN`, more than the none a
showing label needs) and clear of the room's edges and of the planets by 24 px (`EDGE_ROOM`) and by how
far its planet moves in 0.4 s at the speed its center and reach move on screen now, its planet's center
as far inside the screen, and not while the camera eases (a selection's framing, a relax; a player's
needs only the hard limits once the view is still); so a label
drifting off an edge does not fade in only to fade out. At a speed whose margin leaves no room in the
screen, no label appears. A target's label turns near at
`NEAR_PX` and far again only under 88 % of it (`NEAR_BACK`), cross-fading its two looks over 0.18 s
(`LOOK_SECONDS`): each look is a column of its box over its own CLEARED stamp, laid against its
planet's side in a box easing between the two looks' sizes, and the layout decides with the size the
label is heading for. A cut of the view (the way in, `show_whole`, a resize) places every label
afresh with no margins, nothing to glide and no rest started, so a label a cut placed is free to
change at once; a scan's new set fades in at its own planets. The moves are
plain floats per label in arrays sized with the label pool, which grows when a list holds more
targets than the catalog's fields (`_fill_labels`); the loop runs no more once every label and the
marker have stopped and the camera is still. Queries: `label_shown(k)` (true while it shows or fades
in), `label_rect(k)` (the rect it heads for), `label_drawn_rect(k)` (as drawn, scaled), `label_near(k)` (the look it
heads for), `label_side(k)` (0 below, 1 right, 2 left, 3 above, a player's also 4 to 7 the corners, -1 none), `label_alpha(k)`,
`label_room()`, `marker_shown()`. The `system_labels` scenario checks it frame by frame (`tools/harness/README.md`).

**Picking.** A tap (the scene's `WorldInput`, so a drag never picks) picks the planet whose screen
disc, grown to 72 px across (`TAP_MIN`), holds it, a label showing or fading in counting as its planet
where it is drawn, scaled as it fades in (one fading out does not), the nearest center
of several (`pick`). The home planet leaves the map. A target is selected (`select(i)`): the sheet
shows at once, waiting for the field until `OutpostLayouts` says it is laid out (`field_ready`), or
in its cleared state, `field_open` plays, and the camera eases (0.45 s) to frame the planet centered
in the room the sheet leaves (left of it, under the title's row), `SELECT_SHARE` (55 %) of the room's
tighter side across, or less where its reach (a moon's orbit reaches 2.2 radii) would not then lie
inside the room, nearer than the closest zoom where a small planet
needs it (the zoom's range and the pan's bounds then take the framing in; `_select_framing`). Nothing
steps back for the neighbors: what falls behind the sheet is hidden by it, and one poking into the
room or behind the title or the close button is no matter; centered, the selected planet is always
what the room is about. From the tap, through the ease and while the sheet shows, the **selection
marker** (`SystemMap.SelectionMarker`) frames it: four comic corner brackets, each a 9 px paper keyline
under a 4.5 px stroke of the band's color (it reads on space and on a nebula plate), round a square 10 px outside the planet's reach
(`MARKER_GAP`), drawn in code and placed by the labels' loop: it fades in over 0.15 s closing in from
120 % of its size (`MARKER_SCALE`), fades out over 0.12 s where it was when the selection ends, and
when another target is selected fades out where it is and then in at the new planet (a glide
between them would cross a screen the camera's ease sweeps, the new planet often far off it at the
ease's start). Empty
space deselects (`deselect()`), as does the sheet's Back; the camera stays.

**A scan.** The planets change over: the old shrink out while the new set builds off the main thread,
and the new pop in as they arrive (`SystemView`); the camera eases to the new whole system, and any
selection ends. A field cleared rebuilds its planet (dark and smoking) and stamps its label; selected,
its sheet turns cleared.

**Raid targets.** The map draws a list of raid targets and does not know where they come from
(`RaidTarget`, `raid_target.gd`; `RaidTargets`, `raid_targets.gd`). `RaidTargets.of(catalog, state)`
makes the sector's, an outpost (`RaidTarget.OUTPOST`) per field of the sector, in field-index order,
from the field's summary (`OutpostGenerator.summary`, no layout). A target carries its `id`
(`"o:<sector seed>:<epoch>:<index>"` for an outpost, stable within an epoch of one sector, so
another base's sector at the same epoch never shares one and its planets are built anew), `kind`, `index` (the field's, -1 for
anything not an outpost), `name` (the colony's, below) and `owner` ("Rival colony" for every
outpost, `OUTPOST_OWNER`), `band`, `cc`, `loot` (the targets by resource), `seed` (the field's) and `cleared`, and its `place`
(a `Vector2` on the system's plane, world units, the home planet at the origin) and `radius` (world
units). `of` is a static function of the catalog and the state with no node access, and a fresh list
each call; it is presentation and never saved.

**Names.** Each outpost's colony has a name of its own, which the labels and the sheet show where
the sector map's cards showed "Rival colony" before the planetary system: `RaidTargets.colony_name(seed, shift = 0)`, a
pure function of the field's seed, draws one of 400 two-part names, a first part of `NAME_FIRST`
("Fizz", "Krag", "Vesper") and a second of `NAME_SECOND` ("Haven", "Gulch", "Landing"), from its own
`SeededRng` stream (`NAME_SALT`, the seed); the words are made up, in the frontier's bright tone. No
two targets of one list share a name: `of` steps a name another target before it already has on to
the next in the lists' order (`shift`), deterministically. Over the `raid_targets` scenario's
10,000 systems all 400 names appear, and 310 of 60,024 targets were stepped on.

**Places.** `RaidTargets.place_all(targets, sector_seed, epoch)`, which `of` calls, scatters the
targets freely, random per scan and the same for the same sector and epoch in one build, from
`SeededRng` (never `randf`); the places are floats, not bit for bit the same on every platform, which
is harmless as they are presentation and never saved (a server would send the places, or take the
client's). A target's radius is its planet's (`PlanetModels.target_radius` of its seed, 0.45 to
1.25) and it is spaced by its **reach**, the circle its rings and moons stay inside
(`PlanetModels.target_reach(seed, radius)`, about 1.3 to 2 times its radius without moons, up to 2.2
with them); the home planet's reach is 1.92 world units from its center (`HOME_REACH`; its radius is
`HOME_RADIUS`, 1.2, the planet models' two numbers). The targets are placed widest reach first (ties by list order), so the big ones
find room before the small fill in. Target i's own stream (`PLACE_SALT`, the seed, the epoch, i)
draws up to 40 tries (`TRIES`) of an angle anywhere round the home planet and a distance from its
center in a range its band pulls on only softly, before the stretch (`DISTANCES`: easy 3.0 to 6.0,
even 3.4 to 6.8, hard 4.2 to 7.6, the far end held to what keeps the reach inside the bound; another
band, a player's, 3.0 to 7.6, `ANY_DISTANCE`): near hints at easy and far at hard, no more, so
a system may be lopsided, pair planets or leave a wide gap, and no two scans share a silhouette. The
plane is stretched 1.4 along x (`STRETCH`), the screen's width, and the angle is the one the
stretched place shows. A try is kept when the planet's reach lies at least 0.25 (`GAP`) from the
home planet's and from every planet placed, measured after the stretch, and its center distance
before the stretch plus its reach lies within `SYSTEM_RADIUS`, so after it the reach lies inside
the system's ellipse (`SYSTEM_RADIUS` 9.7: semi-axes 13.58 along x and 9.7 along y).
With none kept, a deterministic search: its range at eight distances by 72 angles from a drawn angle
round, then the whole of `ANY_DISTANCE`, then both again at the smallest size
(`PlanetModels.TARGET_SIZES.x`), then rings 1.0 apart past 7.6 with the bound let go until one has
room, so placing always ends; the camera frames the planets where they are (**System map**).
Measured (the `raid_targets` scenario, `tools/harness/README.md`, 10,000 systems of five to seven
fields, and 1,000 each of exactly four and eight): every target placed in its band's range at its
own size, every gap between reaches at least 0.25, everything inside the ellipse; the widest empty
angle about the home planet from about 60 to over 290 degrees (a tenth of the systems under 84, a
tenth over 161; with eight, 50 to 189); the mean distances easy 4.6, even 5.2, hard 6.0. Eight of
the widest planets (reach about 2.7) all fit inside the bound at their own size once in 200
systems: otherwise about two of the eight shrink to the smallest size, and none goes past the
bound. 12 fields still fit inside it; at 48 most shrink and some go past it. One call of `of` costs about 1.2 ms
on the development Mac (six summaries and the places) and keeps nothing: a screen caches its result,
as the system map does, keyed on the sector's seed, epoch, Command Center, capacity and cleared
fields (and the base's Command Center level).

**Players.** Other players join the list as `RaidTarget.PLAYER` targets, from their public cards
(`BaseSnapshot.card_of`'s shape, `online-rules.md`: `user_id`, `name`, `cc`, `points`, `tier`).
`RaidTargets.merge(catalog, outposts, cards)` gives `of`'s outposts, untouched, followed by a target a card in
user id order: `id` `"p:<user id>"`, `index` -1, `name` the player's, `owner` "Player", `band` "", `cc`,
`points` and `tier` the card's, `loot` empty (only a scout tells it), `seed` from the user id.

The cards come from a network, so `RaidTargets.whole_cards(catalog, cards)` reads them first, whatever they are:
every field by its type, a card that is not whole skipped (a user id and a name that say something, a
Command Center level the catalog has, points from 0 to 999,999, `MOST_POINTS`, and a tier from 1 to 99,
`MOST_TIER`, whole numbers; the bounds are far past what play gives and are still drawn whole on a label
and the sheet) and the rest shown. A name loses its control
characters, line breaks among them, so it is drawn on one line. The cards are sorted by user id, a
player listed twice counts once, and only then is the list cut to `MAX_PLAYERS` (3), so the same cards
in any order show the same players. Three is what the rules offer at a time (`online.json`'s
matchmaking `targets`) and what the scene's budget covers (**Known cost**), and with more the labels
crowd until a chip sits nearer another's planet than its own.

The outposts are never placed again, so none moves when players come or go. A player takes a place in
the room left by the same rules (`_place`: the draws, anywhere in `ANY_DISTANCE`, then the search, then
the search at the smaller size; `PLAYER_RADII`, 0.9 and 0.6), its draws from the user id alone. The
players are placed in user id order, each clear of those before it, so **a player's place may depend on
who else is shown**: one who comes can move another whose place they take, whose planet then changes
over to its new place. One that fits at neither size is left out, never put past the system's edge. Over
1,000 systems with one player and 1,000 with three (the `player_targets` scenario) every player fits at
the full size. `RaidTarget.reach()` is a target's reach, whichever its kind.

A player's `hue`, their planet's ground (`art-style.md`, **Another player's planet**), is the user id's
alone, drawn from the arc of the wheel that leaves out the home planet's violet (`HUE_ARC`, 0.87 round
to 0.55), so a player has the same color in every scan and beside anyone. It may be near an outpost's or
another player's: the built ring, the colony and the label tell them apart.

The map takes the players from outside and knows nothing of where they come from (`main._show_players`
gives it the online client's, `online.md`, **In the game**):

| Member | What |
| --- | --- |
| `set_player_cards(cards)` | The players on offer, in place of any before, at any time: open, the outposts and their planets stay as they are and the players' planets that came, left or changed (a level, a place) change over; on the way in they wait for its end, so nothing moves under the star map; closed, they show from the next opening |
| `scout_requested(target_id)` (signal) | A player was selected and their sheet waits |
| `set_scouted(target_id, defender)` | The answer, now or later: the sim's defender without its hidden types (`BaseSnapshot.scouted`). One that is not whole (`RaidTargets.whole_defender`: a building the catalog lacks, a level or a cell out of range, a store that is not a whole number, a key missing, nothing standing to fight but walls and traps) is a failed scout |
| `set_scout_failed(target_id, reason)` | Or why not, a code; `""`, or anything but a string, for none known |
| `player_attack_pressed(target_id)` (signal) | Attack on them; `attack_pressed(index, field)` stays the outposts' alone |

An answer for a player who is not selected, or whose base is in, or for anything that is no player's id,
does nothing; a base that comes after
a failure is taken. While the attack on a player is being begun (`set_setting_off(target_id)`) their
sheet's Attack reads "STARTING..." and cannot be pressed; should it fail, `close_sheet_of(target_id)`
closes the sheet if it is still theirs. Tapping the selected
player again asks nothing new unless the scout failed; selecting them after another target asks
again, as a base changes. When the players change while the map is open, a view on the whole system
eases to the new whole one, any other stays where it is; a selected player who is still there keeps
their sheet, filled from the new card (the camera follows should their planet have had to move), and
one who is gone closes it. The sky's far features keep the places the scan's first fit gave them.

A player's label is lime (`TargetSheet.PLAYER_COLOR`, `NANITE_GREEN`, which no band wears), as are
their marker and the slim orbit round their planet. Far, the chip holds the name, cut with an ellipsis past 120 px (`FAR_NAME`),
a gold rank chevron (turned up, the same for every league) and the points; near, the name (220 px at most,
`NEAR_NAME`), "CC 7 · Raider" and "1,385 points".

**Online words.** `OnlineText.REASONS` (`online_text.gd`) is one line in plain words for every code the
online game can give, a rule's, the server's or a call's; `reason(code, otherwise)` reads it. The sheet,
the toasts and whatever else says why take their words from there, so one code reads the same everywhere
(`player_targets` checks that each code of the rules has its line, `alliance_screen` those of the alliances). `alliance_reason(code)` is the same for an
alliance, which is what `not_found` means there; `news(kind, name)` words a notice (`NEWS`: "You're now an officer of The Night Foxes"),
`asking(names)` those who ask to join, `war_reason(code)` why something of a war's was refused, `war_found`, `WAR_BEGUN`, `war_outcome` and `war_over` a war's news, and `no_session(client)` why nothing can be asked now.
The wording's record, every line before and after, is `docs/plans/wording-pass.md`.

**Target sheet.** `TargetSheet` (`target_sheet.gd`, a `Control`) is the detail's content and
behavior on its own, for any screen to show: `setup(catalog)`, then `show_target(target, field = {})`
fills it from a `RaidTarget` (the band's strip, the name, the Command Center, the loot) and its laid-out
field (`OutpostGenerator.generate`'s shape: the minimap and the four tiles, its defenses, walls,
storages and unprotected storages, the deposits outside its walls); with no field yet it shows
the **waiting** state, the minimap's ground alone, every tile's figure "?" (`WAITING`) and Attack
disabled, until `set_field(field)` brings it (or `show_target` again with the field). A **cleared**
target (`target.cleared`) shows cleared, with or without its field: its minimap grayed halfway by the
locked cards' shader under the cards' CLEARED stamp (the `star` and "CLEARED" on a yellow strip turned
-8 degrees, `TargetSheet._stamp`; centered and scaled down until it lies
6 px inside the minimap), "CLEARED. A SCAN BRINGS NEW TARGETS" (`CLEARED_LINE`, `SectorHeading`,
wrapping) over the buttons, and Attack disabled. It emits `back_pressed` and `attack_pressed(index,
field)`, the target's index (-1 for a target that is not an outpost) and the field shown; Attack does
nothing while waiting. Units out on an attack the server has still to settle are not sent to an outpost, and
with no other Attack is refused, "All units are busy / Still confirming your last attack", or, with none out and some on their way to another member, "All units are busy / Sending your donation..." (the limit
and its reason: `online.md`, **In the game**). A **player** shows the same way, their scouted base as `{"defender": ...}` in
the field's place: the name (always cut to the room it has), their league's name ("RAIDER", lime) where a band
stands, on the minimap's strip or its tag; the loot, `RaidTargets.loot_of(catalog, defender)` (each
resource's `loot_pct` of what is stored, where a building standing holds or makes it, as the sim
counts it), set on the target before its field; and in the fourth tile their league points instead of
the unprotected storages. A building under its first construction (level 0) is neither counted nor
drawn, as the battle leaves it out. Waiting, "SCOUTING..." stands in the loot's place. `show_failed(reason)`
shows a scout that failed: why, in words for every code of `online-rules.md` and
`online.md` (**Online words**, in capitals; for any other "CAN'T SCOUT THIS BASE"), on the cleared line's place over
Back, the minimap grayed, "Unknown" for the loot and no Attack. Its `audio` plays Back's and Attack's taps (the system map
hands it its own; without one they are silent). `set_field` takes no index, so a host that hears
`OutpostLayouts.field_ready(index)` checks that index against the shown target's before calling it.
While the player's own shield stands, a line over the buttons says what attacking does to it, after the
shield's mark: "Attacking cuts your shield by 3h 00m", or "Attacking ends your shield" with no more than that left
(`set_shield_cost(text)`, the words `OnlineText.shield_cost`'s, by the rule itself; `main.gd` hands them on as the map opens and each second). The
sheet of an outpost, or of a player who cannot be scouted, has no such line. On a **war's base** (`set_war(target_id, words, can_attack)`), after the
units' mark, the line says instead how the player stands to attack it: "Battle starts in 2h 10m", "2 attacks left", "You already attacked this
base", "You're not in this war", "War ended" (`WarPage.aim_at`), and only with attacks left can Attack be pressed.
Queries: `shield_cost()`, `target()`, `field()`, `is_waiting()`, `minimap()`, `stamp()`, `cleared_line()`,
`attack_button()`, `back_button()`, `has_failed()`, `name_label()`, `loot_line()`, `tile_texts()`; `TargetSheet.color_of(target)` gives a target's color, `TargetSheet.band_skulls(catalog)` gives each band's skulls, and
`BAND_COLORS` each band's color. The sheet is `MOUSE_FILTER_STOP` over its own
rect, so no touch on it reaches what lies under it, and its containers are IGNORE; it plays its own
buttons' taps in any host, and its host the sound of its opening (the system map's `field_open`).
**Wide** (820 px or more) it is the sector map's detail as it was, two columns (the minimap also no
wider than the right column leaves). **Narrow**, under 820 px across (`WIDE_MIN`: the minimap's least side, the gap and Back's
and Attack's widths), as docked in a column at the right of a screen, it stacks its columns
(`_arrange`, on a resize): on top the minimap, with the legend beside it taking the width left
(wrapping into rows), the minimap as large as the legend's widest chip and the column under it leave,
64 to 540 px (`NARROW_MINIMAP_MIN`, lowered from 120 so the sheet fits the notched phone whole, open
or cleared, in the system map; under about 300 it takes the scan plate's look), 12 px over the
rest (`NARROW_GAP`); under it the right column as one, the name cut with an ellipsis where it would
run past the width with the chip at the right end, and Attack taking the width Back leaves. Stacked
with the minimap under 130 px (`RIBBON_MIN`: the notched phone's, open or cleared; 150 for a player, `PLAYER_RIBBON_MIN`, as the longest league's name needs), the band's strip would cover much of the plan, so it
leaves the minimap (which keeps the band's color in its frame) for a tag in the name's row: the
band's word in ink and its skulls (20 px) on a slanted box of its color with a 3 px ink border and
shadow (`band_tag()`). Measured
on the template base's hard field (loot chips in two rows): at 420 px across it holds without
clipping from 720 px tall (minimap 201 px) down to 640 (688: 169 px; 642, the harness's notched phone:
123 px); its least width is 348 px (the tiles' words and the buttons). With the minimap down to 64
px it holds lower still: at 434 across, as the system map docks it on the notched phone, about 584 px
tall, 620 cleared (the system map's `SHEET_FLOOR`). Shorter or narrower than that, it overflows at
its bottom or its right by the shortfall, and nothing scrolls in it. A cleared target's
line takes about 26 px more, so cleared it holds from about 668 px tall at 420 across with the
minimap at 120. Its tiles' and buttons'
hard shadows fall up to 8 px outside its rect, at the right and the bottom, as everywhere in the
HUD, so a screen docking it leaves that room.

**Drawn parts.** The sheet's chips, swatches and tiles and the stamp's strip and star are each one
triangle array (`TargetSheet.Art`: the HUD's `MarkArt`, its icons over slanted boxes drawn with
`InkBox.slab`), drawn at the place the containers gave each part's room, a turn included. The
drawing is kept while every room stays where it was and shows as it did; a room that moves, resizes,
shows or hides builds it again.

**The minimap** (`TargetSheet.Minimap`) draws a field from above with `HudIcon.Pen`, one triangle array,
on a trough tile (`TROUGH`, a 4 px ink border, a hard shadow: 7 px),
the field 10 px in from the tile's edge (`TILE_INSET`), in one of two looks by its size. Under 6 px a
cell (`BOLD_CELL`: a narrow sheet's small minimap) it is a **scan plate**: the field's ground (`FIELD_DARK`) in a 4 px
frame of the band's color inside a 2 px ink edge, square cornered; a stepped vignette, three discs
darkening it toward the rim; a faint 6×6 ink grid (10 %); the walled compound as one polygon, the
convex hull of the wall cells, in the walls' gray (`HULL_MID`) at 40 % with a 2 px ink line; then every
defense a 6 px red disc with no outline (on a hard field they cluster into a red ring inside the
compound), every storage (a deposit is one) a 7 px gold square, and the Command Center a 16 px violet
(`ANTIMATTER`) diamond in a 2 px ink ring, drawn over both; nothing else. At the detail's size it keeps
the **chunky drawing**: the field (48×48 cells and one cell of margin) as a field-dark rounded square
with an ink outline and a shadow, every building but the traps a flat fill in its role's color inset a
little from its footprint, with an ink outline and a shadow: the Command Center violet, defenses red,
storages gold, other buildings cream (`HULL_LIGHT`), walls a plain gray fill. `show_band(word, color,
skulls)` sets the band's color (the plate's frame) and, given a word, the band's strip over the
top-left corner (the detail's): a slanted box of the band's color with a 3 px ink border and a 4 px
shadow round the word in Bangers 26 in ink (`SectorRibbon`) and a skull (24 px, the set's paper skull) per step of
difficulty; without a word it takes the color alone. Its drawing is
kept (**Known cost**).

**Layouts.** The fields are laid out (`OutpostGenerator.generate_field`, up to 25 ms for a hard
field, about 100 ms for six at Command Center 10) off the main thread by `OutpostLayouts`
(`outpost_layouts.gd`), a node the map adds under itself: one `WorkerThreadPool` task per field
(`OutpostLayouts.LayoutJob`), started in the frame after a request (the system map asks for a
selected target's field), handed the sector's seed, epoch,
Command Center and a copy of its capacity (never the `BaseState`), and collected in `_process` as
they finish, one a frame, `field_ready` said for each. The generator touches only
its own state, its own `SeededRng` and the `Catalog`, which nothing writes after loading, so a layout
is the same, byte for byte, as on the main thread. The fields are kept for the sector's seed and
epoch: a scan or another base (Reset, Template) lays them out again, and a task of an older epoch is
collected and dropped. A sheet shown before its field arrived waits in its waiting state for
`field_ready`. Closing the map leaves the tasks to finish and be
collected (none starts while it is closed); leaving the tree waits for every one, so quitting with
tasks in flight is safe. Once all the epoch's fields are in (its five to seven: the kept list is
sized to the epoch's count at each request that finds a new seed or epoch), processing stops and nothing is laid out or drawn per
frame. Its API, for any screen: `setup(catalog)`; `request(state, index = -1)`, wanting the fields of the
state's sector, all of them or field `index` alone (true when its seed or epoch changed and the
fields kept were dropped); `release()`, no more tasks until the next request; `field(index)`, the
field kept or {}; `field_now(index)`, the field at once (its task waited for, or laid out then);
`is_done()`; and the signal `field_ready(index)` as each field is kept, so a caller never polls. The
fields kept outlast a release: a screen closed and opened again within an epoch finds them laid out.
Every call and the signal are on the main thread, the node in the tree; a field handed out is the
one kept and shared, read and never changed. A sector that moved on (a scan, another base) is not
followed until the next request: while its seed or epoch differs from the last request's no task
starts and `field_now` gives {}. Leaving the tree waits for every task and drops its result,
emitting nothing.

**Known cost.** The planets are built once an epoch, off the main thread (`SystemView`), and the
labels laid out only when the view moved; nothing per planet runs per frame. The raid targets are
kept for the snapshot they come from (the sector's seed, epoch, Command Center and capacity), its
cleared fields, the players' cards and the base's Command Center level, so they are made again by a scan, another base,
a raid or a new level, not by an open or a refresh. The sheet's drawings are kept (**Drawn parts**). On the
development Mac, rendered, the system's scene draws 21 draw calls and about 23,100 primitives with
the template base's real planets. The scene's budget, beyond the HUD's own, is 40 draw calls, and 30,000
primitives without players or 36,000 with up to three. The players' room is more, not taken out of the
outposts', because they are three more worlds drawn and the outposts of a heavy scan alone reach about
29,000, while the draw calls, the costlier measure on a phone, stay well inside their limit; a phone is
unmeasured, as everywhere (`docs/project_overview.md` §2.3). Over 1,500 scans at Command Center 10 the
heaviest draws 29,072 primitives without players and 35,588 with three at Command Center 10 (medians
22,336 and 28,852), in at most 30 draw calls (the `player_targets` scenario, which checks all three). No frame of
the way in passes about 12 ms while the planets build in the background (`system_map` scenario).

`open(state, quick = false)` shows it (**The way in and out**); `refresh(state)` fills the header,
the hint, the planets and the labels (after `BaseState.changed` while it is open, once in the frame,
`main._process`: a scan, a raid); `tick(state)` (the one-second tick) sets Scan's countdown, its text
only when the seconds changed; `leave()` leaves the way it came; `close()` hides it at once and emits
`closed`; `warm()` compiles the planets' one new shader and the star map's, which `main.gd` calls at boot.

**Touch.** The screen's root, its labels' holder and every label, and its layout containers are
IGNORE, so a touch on empty space or a label reaches the scene's `WorldInput` (`_unhandled_input`),
which pans, zooms and taps; the header's buttons, the title's slab, the hint and the sheet's panel
are `STOP`, so a tap or a drag
starting on them reaches nothing under them (the sheet's scroll takes the drags it scrolls by). While
the way in or out runs, a touch skips it and goes no further. `main.gd` takes the base's
`WorldInput` out of the tree while the map is open and puts it back on `closed`, so no touch reaches
the base, a pinch included.

**Queries for the harness** (on `main.system_map`): `is_open()`, `is_moving()` (the way in or out
under way), `phase()` (`SystemMap.Phase`), `finish_transition()`, `instant`; `view()`, the
`SystemView` (its `camera`, `input`, `targets`, `planets`, `home`, `is_changing()`,
`finish_change()`); `show_whole()`, the whole system at once; `select(i)`, `deselect()`, `selected()`
(-1 for none), `selected_field()`, `pick(screen_point)` (0 the home planet, i + 1 target i, -1
none); `is_sheet_open()`, `sheet()` (the `TargetSheet`), `sheet_panel()`; `planet_count()`,
`planet_center(k)`, `planet_radius(k)`, `planet_reach(k)` (screen pixels, at the last layout; k 0 the home planet);
`label(k)`, `label_shown(k)`, `label_rect(k)`, `label_near(k)`, `label_cleared(k)`, `label_lines(k)`
(the name, the owner's line, "N skulls" and the far chip's total; the home planet's two lines);
`whole_framing()`, `room(with_sheet)`; `scan_button()`, `close_button()`, `header_controls()` (the
title's box, Scan and the close button), `hint_shown()`, `hint_strip()`.

## Settings

The gear at the top right opens a panel under it, 10 below, its right edge on the gear's: the HUD's
panel shape (`PanelContainer`'s, the floating panel with its halftone), 360 wide (`SETTINGS_WIDTH`). A "Settings" title
(`InfoTitle`) beside its close button, the cross (`CloseButton`, 56×56); a row "Music" and a row "Sound",
each its name (`SettingsLabel`, Lilita One 22, 90 wide) and an `HSlider` 0 to 100 in steps of 1,
56 tall, filling the rest, so the whole row's height takes the finger: the meters' trough (an `InkBox`
in the trough's color, 24 thick, a 4 px ink border and a 5 px shadow, slanted -14 degrees) that a
yellow fill with its band (the same shape, no shadow) fills up to the knob, a square of paper 34 on a
side slanted as the trough, in a 4 px ink border over a 4 px hard ink shadow, and
under the finger sunk onto its shadow, still paper (cyan is only the selected and the safe), both
drawn into a texture at setup (`_knob`); the wheel moves neither. Then **Mute**, a toggle that says
its state rather than lighting up: "SOUND ON" (Bangers 27 in ink) on paper with the `speaker` mark in
ink at its left (`MuteButton`), and pressed, "MUTED" in paper on the alert red with the `muted` mark
in paper (`MutedButton`, the same in every state), slanted -8 degrees with a 5 px shadow, 56 tall
(`_show_mute`). All on `Audio` (`audio.md`): Music sets the `Music` bus, Sound
the `SFX` and `UI` buses together, as they move (`set_volume(bus, v, false)`), kept in the settings
file when let go (`drag_ended`) and when the panel closes; the Sound slider let go plays a tap at its
new level. Mute is `Audio.set_muted`: Master to 0, its volume kept to bring back. The panel opens on
what `Audio` has now. It stops touches on it as panels do, its rows IGNORE; the gear and the panel
open and close with `ui_open` and `ui_close`, and the base's ambience ducks under the open panel. The base's HUD only: the HUD hides in a battle, and the
system map hides it with the other base parts (`show_base`).

## Sounds

The HUD plays its own sounds on `audio` (main's `Audio`, `audio.md`, **Hooks**). `_button(text,
size, variation, tap)` connects its `pressed` to the tap it names: `ui_tap` (the default: Build,
the Train button, Expedition, Log, a Replay, Place, Train, the upgrade), `ui_tap_soft` (the close buttons, Close,
the debug chips, the gear, Mute, the Battle log's close), `ui_tab` (the tabs, the Train panel's and its chooser's chips), `card_press` (the build and army cards), `cancel` (Cancel), or none
(a queue entry's cancel, whose refund or refusal sounds). The build and army panels and the Battle log play `ui_open` and
`ui_close` whenever they slide, by any path, while the HUD shows. A disabled card (locked, or refused for now) takes no
press, so its `gui_input` is read: a finger lifted within 16 px of where it came down
(`DENY_SLOP`) plays `ui_denied`, a drag that scrolls the strip nothing. `show_message(text, kind,
sound)` plays the kind's sound (`TOAST_SOUNDS`: `toast_info`, `ui_denied`, `toast_reward`) unless
`sound` names another (a refund's `queue_refund`); a refusal's buzz goes through `_deny`, once in a
frame however many refusals ask for it (a disabled card's press and a refused command's toast
together). A resource's meter filling plays `meter_full` (`_set_full`), not on the first refresh,
which only records the amounts. The sounds a refresh makes rather than a tap (`meter_full`, the
panels sliding) play only while the HUD shows: in a battle it is hidden, and the base still ticks
behind it (`main.open_battle` hides it before deselecting, so a panel that closes then is not
heard). `is_panel_open()` (the build, army or settings panel or the Battle log, open or opening) is what `main.gd`
ducks the base's ambience under.

## Safe area

The root holds every part but the build panel, the army panel and the Battle log, so their anchors and margins are relative to the
safe area, the part of the screen clear of notches and the home indicator.

`apply_safe_area(inset: Rect2)` lays the root out inside `inset`, a rect in the HUD's own
coordinates (the viewport's visible rect: 1280×720 on a 16:9 screen under the `canvas_items`
stretch), by setting its offsets. It pads the build panel's content, the army panel's and the Battle log's, by
the same inset on the left, the right and the bottom, and sets their height for the screen's.
`fit_safe_area`
fits it to the device (the rect is `Hud.safe_area(viewport)`, static, which `BattleHud` uses too) in `setup`, on `get_viewport().size_changed`, and once a second from `main.gd`'s
tick (not on every `refresh`), since turning a phone over moves the notch to the other side
without a resize: `DisplayServer.get_display_safe_area()`, in screen pixels, is clipped to the window
(`window_get_position`, `window_get_size`), made relative to it, and scaled by the visible
rect's size over the window's. It is applied only when it differs from the last rect fitted
this way. On desktop the safe area is the screen's usable rect: while the window lies inside
it the result is the whole visible rect, and a window reaching outside it (over the menu bar,
say) is inset to the part inside. A window with no size (a headless run) gets the whole
visible rect. The harness calls `apply_safe_area` to try a notch-like inset on a desktop window;
that inset stays until the device's safe area changes.

## Battle HUD

`src/game/battle_hud.gd`, `BattleHud`: the attack HUD, a `CanvasLayer` `main.gd` adds beside a
battle (`battle-view.md`) while the base's HUD is hidden. It takes the base HUD's theme
(`Hud.ui_theme()`) and its pictures (`Hud.preview()`), reads the `BattleView` and its sim, and
reports presses to the view (`select_unit`, `select_ability`, `speed`, `surrender`, `leave`); it
never changes the sim itself. Its root takes no touch and sits in the safe area (`Hud.safe_area`,
fitted on a resize and when the timer's second changes); the tray and the two dims reach the
screen's edges and pad their content into it. Its panels and buttons take their touches. It is in
the Ink and Action look (**Theme**), its parts the theme's `InkBox`es.

| Part | Where | What |
| --- | --- | --- |
| Status | top left | a slanted caption box (`BattlePanel`: the panel's fill, a 4 px ink border, a 6 px hard shadow, slanted -8 degrees): the time left as `m:ss` (`seconds_left`) and the destruction as "41%" (`destruction_pct`), both Bangers 30 in paper (`BattleFigure`), "destruction" dim beside it at 17, and the three stars, `HudIcon`'s `star` at 34 px: the yellow sticker once won, in the trough's color (`tint`) until |
| Loot | top center, 14 apart | a paper chip per resource (`BattleLootChip`: paper, a 4 px ink border, a 5 px shadow, slanted -8 degrees): the resource's icon in full color at 28 px and the amount taken so far (`loot()`, `Format.short`) in ink at 22 |
| Speed and End | top right, 24 apart | speed 96×64, a paper secondary button (`BattleBarButton`), `1x`/`2x` toggling `BattleView.speed` through `SPEEDS`; End 140×64 in alert red with paper text outlined in ink (`EndButton`), which opens the confirmation; both Bangers 32 with a 5 px border and an 8 px shadow, slanted; both disabled once the battle ends |
| Deploy tray | docked along the bottom across the screen's whole width, its content padded into the safe area | the docked panel (`BattleBar`: the panel's fill, a 6 px ink line along its top, the halftone, as the build panel) holding one strip that scrolls sideways with no scroll bar: a card per unit type brought, in sorted order, then a 4 px ink divider and a card per ability brought (above 0), in the catalog's order. Where more cards lie beyond an edge the strip fades into the panel there (`Hud.StripFade`, the build panel's), so no card is cut hard. On an attack on a player, a type of which other players lent some has a paper chip over its card's top left corner, reaching into the gap before the card so that it covers no more than a corner of the picture's head, "3 ALLIED" (`DeployLent`, 17 px in ink): how many of the count are lent and left. Those go first, and the chip with the last of them. It is drawn with the card's other chips, so it costs its text's draw alone, and is touched only when the count changes. Cards PASS, so a drag on one scrolls the strip; the panel stops every touch on it |
| Confirmation | centered, over the ink at 55 % across the whole screen that takes every touch while it is open, so no tap or drag beside the panel reaches the field | the floating panel (`PanelContainer`'s): "End the battle?" (Bangers 30), Keep fighting (cyan, the safe choice, `ConfirmButton`, 220×72) and End battle (`EndButton`, 200×72), which surrenders (`BattleView.surrender`) |
| Result | on `ended`, over the ink at 55 % across the whole screen that takes every touch; the panel centered in the safe area | below |
| Toast | top center, 96 down | the base's toast (**Messages**: `ToastPanel`, its mark and `ToastText`), with the refusal's mark: a refused cast (`cast_failed`): "Can't cast there" (`blocked`, off the field), "None of those left" (`none_left`); a refused deploy (`deploy_failed`): "Can't deploy there" (`blocked`), "None of those left" (`none_left`: a tap never meets it, since a card run out is let go at once, but a smear can when a frame steps several ticks and the type runs out between two); faded after a second. `ToastKind` (the show function's argument, `INFO` by default) picks the mark: the alert for a refusal, as every toast here is, the information mark for anything else |

**Deploy cards.** 112×132 (`CARD_SIZE`), the build cards' language small: paper with a 4 px ink
border and a 7 px shadow, turned -1.1 degrees, or every second card in the strip +0.9 and 3 px
lower; a header block 80 tall (`CARD_HEADER`) in the card's color with its lighter band and the
halftone, a 4 px ink line under it: the army's orange (`MaterialKit.ARMY`) for a unit, the ability's
effect's color (`Hud.ABILITY_COLORS`) for an ability. Their variations are
`Hud.deploy_variation(tint, state, alternate)`, built for each of those colors in the theme. On the
block the unit's picture (70×70, at its attacker's level's tier) or the ability's emblem at the same
size (**Icons**); across the block's foot the name on a slanted ink strip, turned -2
degrees, in Bangers 19 in paper with its letters spread 1 px (`DeployName`), or, when that is wider
than 94 px (`NAME_ROOM`), tight (`DeployNameTight`), or at 17 (`DeployNameSmall`); a name wider than its room even then
(none shipped is) is cut at 94 px with an ellipsis, so it never runs past its strip; at the
lower right the count left (`left_to_deploy`, `left_to_use`) as "×40" in Bangers 20 in ink on a
yellow chip (a 3 px ink border and shadow, slanted -8 degrees). What a card draws over its picture
(the strip and the chip) is one triangle array (`BattleHud.DeployArt`), redrawn only when its state
or its labels change. The states:

- **Selected**: the card and its content rise 8 px (`CARD_LIFT`), its border turns cyan and 5 px
  (`SELECTED_BORDER`, `InkBox.border_color`), its name strip cyan with ink text; the picture and the
  block are as they were. A press on a card selects it or, on the selected card, lets it go; the
  first unit card starts selected. An ability's card selects the ability and lets the unit type go,
  so the red zone hides (a unit card's press does the reverse); a tap on the field then casts it at
  the cell, anywhere on the field (`BattleView.cast`); a drag pans.
- **Spent** (none left): the locked build card's look, the card `LOCKED_CARD`, the block
  `LOCKED_BLOCK` with no band, the name strip `DARK_STRIP`, the picture or emblem grayed
  (`locked.gdshader`), its chip reading "×0". A type run out is let go.
- **Pressed**: lighter and sunk onto its shadow with its content, as every card.

**Result.** The floating panel (**Shapes**: the panel's fill, a 5 px border, a 10 px shadow, the
halftone in its top-right corner), 780 wide (`RESULT_WIDTH`), or the safe area's width less `MARGIN`
either side when that is less; its column, top to bottom, 10 apart:

- the banner, 560×84: "VICTORY" in Bangers 60 in ink on yellow with its band when a star was won,
  else "DEFEAT" in paper outlined in ink on alert red, slanted -8 and turned -2 degrees, over a slab
  9 px down and right in alert red (a victory) or ink (a defeat) in a 5 px ink rim; one triangle
  array (`BattleHud.Banner`, the theme's `BattleBannerVictory` and `BattleBannerDefeat`);
- the three stars at 80 px, the middle one 10 px higher and 1.14 times the size, stickers with their
  hard shadow: the yellow star when won, in a dim violet (`UNWON`, `3B3480`, `tint`) when not;
  one triangle array (`BattleHud.ResultStars`);
- the destruction, "41%" in Bangers 44 in yellow, "destruction" dim at 22 beside it;
- "LOOT" on a victory, "LOOT KEPT" on a defeat (Bangers 21 in paper), over a paper chip per
  resource as the loot's at the top: its icon at 34 px and "+175,131" in ink at 24; when every
  amount is 0, only "No loot", dim, with no heading, on a victory as on a defeat;
- "ARMY DEPLOYED" (or "NO UNITS DEPLOYED") over a tile per unit type deployed (the result's
  `deployed`) and then, after a 12 px gap, per ability used (`abilities_used`): paper, 72×72, a
  4 px ink border and a 5 px shadow, turned -2 and +1.5 degrees in turn (their boxes one triangle
  array, `BattleHud.TileArt`), the unit's picture at 60 px or the ability's emblem at 48 (`TILE_EMBLEM`: its picture reaches past
its square, so at 48 it keeps inside the tile's paper and runs under the count's chip no further than a
unit's picture, which `battle_view` checks), and the
  count "×40" in Bangers 20 in ink on a yellow chip reaching 8 px past the tile's lower right corner;
  the tiles 14 apart, in rows that wrap: eleven unit types and three abilities take two rows and fit
  at 1280×720 with nothing scrolled;
- Return, "RETURN TO BASE" (`CommitButton`, yellow, 300×72), centered at the foot, under the content,
  which leaves the battle (`BattleView.leave`).

The tray hides and Speed and End are disabled. The result's sting plays with the banner and each
star won chimes (`audio.md`, **Battle**).

**An attack on another player** (`BattleView.Mode.PLAYER`, `battle-view.md`, **Attacks on players**) shows
its result at once, from the battle fought here, and the server has the last word. The same strip a
replay that differs has, under the stars, says where it stands, and the lines are as close together
for it (`NOTE_GAP`):

| State | The strip | The card |
| --- | --- | --- |
| Waiting | "Confirming result..." in ink on paper (`PendingNote`) | the battle's own stars, destruction and loot, its three chips shown even with nothing taken |
| Settled (`settle(outcome)`) | "+30 league points" on yellow (`ReplayNote`); "Result updated: +12 league points" when the server's battle gave something else | the server's stars, destruction and loot, the league's bonus added to it, "LOOT + WIN BONUS" over it when there is one; corrected, the tiles are the units and abilities the base was charged for |
| Does not count (`call_off(why)`) | "This attack didn't count: Signed in on another device" in paper on alert red (`AlertNote`); "Attack timed out: -14 league points" for one submitted after its time, "Attack rejected: ..." for one it could not run | "NO RESULT" on the defeat's banner, no star, "NO LOOT" over empty chips, "ARMY RETURNED" over the tiles |

A war's attack (`BattleView.war`) takes nothing and moves no points: the top's loot chips are hidden, the card has "No loot" in the chips' place, and the strip counts
the stars it added to the alliance's, "War attack: +2 stars" or "War attack: no new stars" ("Result updated: ..." when corrected, "Attack timed out: no stars" for one that does not count).

Every state fills the same places, the strip one height in all three, so the card does not move when the
answer comes. Return works in all of them: leaving early loses nothing (`online.md`, **In the game**). In
mid-battle `call_off` ends the battle, and the card comes up in the last state.

**A replay** (`BattleView.Mode.REPLAY`, `battle-view.md`, **Replays**) has no tray and no
confirmation to answer: in End's place **Exit**, the same alert red button, leaves at once, since a
replay costs nothing to leave. Where the tray would be, 20 px up from the safe area's bottom center, a
plate says what this is: "REPLAY" in Bangers 30 in ink (`ReplayText`) after the clock at 30 px, on a
paper caption box (`ReplayPlate`: a 4 px ink border, a 6 px shadow, slanted -8 and turned -2 degrees;
it takes no touch). The time, the destruction, the stars, the loot and speed are as in a battle. At
the end the result shows as after a battle, the plate now on its banner's top left corner, and its
one button reads "BACK". A replay that did not end on its battle's hash does not pretend to: under the
stars a yellow caption strip reads "Replay doesn't match the original battle" in ink (Lilita One 19
on `ReplayNote`: a 4 px ink border, a 5 px shadow, slanted, turned -1 degree), and the card's lines stand
4 px apart (`NOTE_GAP`), so that with two rows of tiles it still fits a phone's safe area 34 px short
of the screen's bottom.

Every part takes a variation of its own, made in the Battle HUD block at the end of `_make_theme`
(`BattlePanel`, `BattleLootChip`, `BattleBarButton`, `EndButton`, `BattleBar`, the deploy cards',
the banners', `BattleTileChip` and the `Battle*` and `Deploy*` labels), or the base HUD's
(`ConfirmButton`, `CommitButton`, the floating panel, `ToastPanel`). Every control tapped mid-battle
is at least 64 tall; no text is under 17 px.

The top bar's text is set on the view's `stepped`, only where what it shows changed: the time,
the destruction, the stars and each card's count are kept as ints and formatted only when one
moves, and the loot is read (`BattleSim.loot()` builds a dictionary) only after a building has
fallen (`BattleView.falls()`), so a refresh with nothing changed allocates nothing. The HUD's own
draw calls (the frame's with it shown less the frame's with it hidden, the battle paused): 75 on
the tray with every type, 76 on the result with every type (74 and 80 before the Ink and Action
pass). Queries for the harness: `card(unit)`, `card_count(unit)` ("×40"), `card_picture(unit)`,
`ability_card(ability)`, `ability_count(ability)`, `is_card_selected(id)` and `is_card_spent(id)`
(a unit type's or an ability's), `timer_text()`, `destruction_text()` (the number, "41%"),
`stars_lit()` (the stars won), `speed_button()`, `end_button()`, `is_confirm_open()`,
`confirm_end_button()`, `keep_button()`, `is_result_open()`, `result_lines()` (the title, then every
text under the banner in order: the destruction, the headings, the loot's amounts, each tile's
count), `result_tiles()` (each unit type deployed and ability used with its count's text),
`result_panel()`, `result_dim()`, `result_content()` (what lies between the banner and Return),
`return_button()`, `result_note()` and `result_note_text()` (the strip under the stars and its words), `replay_plate()` (null but in a replay), `deploy_bar()` (the tray, null in a replay), `ability_bar()` (its abilities' part: the divider and
their cards), `tray_strip()` (the tray's `ScrollContainer`), `apply_safe_area(area)` (to try a notch-like inset), `tray_fade(left)` (whether its fade
shows at that edge), `toast_text()`.

## Signals

| Signal | Emitted by | `main.gd` connects it to |
| --- | --- | --- |
| `build_pressed(type)` | a build card | `placement.begin_place` |
| `confirm_pressed` | Place (Done while painting) | `placement.confirm_place`, which ends paint mode while painting |
| `cancel_pressed` | Cancel | `placement.cancel_place` |
| `upgrade_pressed` | the upgrade button | `placement.upgrade_selected` |
| `close_pressed` | the info panel's close button; Build, opening the panel over the info panel | `placement.select(0)` |
| `reset_pressed` | Reset base | `main._reset_base` |
| `template_pressed` | Template base | `main._template_base` |
| `practice_pressed` | Practice raid | `main._practice_raid` (`battle-view.md`) |
| `train_pressed(id, unit)` | a training card | `main._on_train_pressed`: `placement.train`, an error toasted |
| `cancel_training_pressed(id, unit)` | a queue entry | `main._on_cancel_training_pressed`: `placement.cancel_training`, "Refunded" or the error toasted |
| `research_pressed(unit)` | a research card | `main._on_research_pressed`: `placement.research`, an error toasted in `research_error_text` |
| `make_pressed(id, ability)` | a making card | `main._on_make_pressed`: `placement.make`, an error toasted |
| `cancel_making_pressed(id, ability)` | a making queue entry | `main._on_cancel_making_pressed`: `placement.cancel_making`, "Refunded" or the error toasted |
| `research_ability_pressed(ability)` | an ability's research card | `main._on_research_ability_pressed`: `placement.research_ability`, an error toasted in `research_error_text` |
| `expedition_pressed` | the Expedition button | `main.open_system_map` (**System map**) |
| `select_pressed(id)` | the Train panel: opening, a tab, a chip (0 on a locked tab) | `placement.select` |
| `replay_pressed(row)` | a Battle log card's Replay | `main._on_replay_pressed` (**Battle log**) |
| `revenge_pressed(row)` | a Battle log card's Revenge | `main._on_revenge_pressed` (**Battle log**) |
| `league_asked` | the league as it opens, and its Retry | `online.refresh_board` (**League**) |
| `alliance().asked`, `wanted_view`, `wanted_search`, `wanted_more`, `wanted_session` | the alliance's panel | `AllianceLink`, which asks the client (**Alliance**) |
| `alliance().wanted_war` | the war's page as it opens, and its Retry | `online.wars.refresh`, by `AllianceLink` |
| `alliance().base_pressed(base)`, `replay_pressed(defense)` | the war's page | `main._on_war_base_pressed`, `main._on_war_replay_pressed` (**War**) |
| `defenses_shown(rows)` | the defense report, as it shows | `online.told_defenses` (**Defense report**) |
| `skip_war_pressed` | Skip war | `online.wars.skip` |
| `raid_pressed` | Raid me | `online.raid_me` (`online.md`, **Raids while a player is away**) |

## Queries for the harness

Read-only, so a scenario never reads a private member (`tools/harness/README.md`):
`build_button()` is the Build button; `is_menu_open()` whether the build panel is open or opening;
`build_panel()` the panel itself; `close_button()` the panel's close button;
`tab_button(category)` and `entry_button(type)` return the tab's and the card's `Button`;
`entry_status(type)` is a card's state in words (**Cards**); `entry_cost_row(type)` its cost row, inside
its turned content; `entry_preview(type)` its picture (null until
rendered); `previews_done()` whether every type's picture has been made (in a headless run,
gone through); `entry_strip()` the `ScrollContainer` the cards scroll in; `resource_panel(res)`
is the top bar's meter for a resource and `resource_fill(res)` its fill, whose parent is the track it grows across
(its first child carries the stripes' `ShaderMaterial`, whose `full` is the full state);
`place_button()` is the place bar's `Place` (or `Done`); `drones_panel()` is the `DroneRing`,
whose `free_count()` and `total_count()` are the counts it shows; `reset_button()` and
`template_button()` are the debug row's Reset base and Template base, and `practice_button()` its
Practice raid (null in a release build). `ui_theme()` and `preview()` hand the theme and the
pictures to the battle's HUD.
The army: `housing_text()`, `housing_bar()` and `housing_fill()` are the training header's
housing meter's text ("used / capacity", or the no-Hangar line), the meter (hidden with no Hangar)
and its fill, whose parent is the track it grows across; `info_panel()` is the info panel,
`action_button()` its Train, Make or Research, `move_button()` its Move and `info_detail()` its stats
in words (a change written "600 → 800"); `info_picture_key()` the key of the picture its tile shows
or waits for, `ModelPreview.building_key(catalog, type, level)` of the selected building (so the same
key for two levels that show one model) and `info_picture()` the picture (null until it comes);
`upgrade_content()` the upgrade button's content (its word's row and its details' row);
`upgrade_button()` its upgrade button (hidden while busy and at the top level),
`upgrade_progress()` the busy building's meter's words ("" when not busy) and `upgrade_fill()` its
fill, and `info_maxed()` whether the "MAX LEVEL" chip shows; `army_panel()` the army panel, `is_training_open()`, `is_making_open()` and
`is_research_open()` which page it shows (open or opening),
`army_close_button()` its close button and `army_title()` its header in words; `train_card(unit)` and
`train_card_info(unit)` a training card and its housing in words (or, locked, its reason), and
`train_card_chip(unit)` its count in words, "Housed N"; `army_card_cost_row(card)` any army card's
cost row (inside its turned content, as `entry_cost_row`'s); `queue_shown()` the queued units (or
abilities) the queue column shows (none on the research page), `queue_entry(index)` an entry's
cancel button, `queue_card(index)` its whole card, `queue_scroll()` the column's scroll and
`queue_head_status()` the head's state; `make_card(ability)` and `make_card_info(ability)` a making
card and its stock in words (or, locked, its reason);
`research_card(unit)`, `research_card_lines(unit)` (its level and its last line in words), the same
for an ability (`research_ability_card(ability)`, `research_ability_card_lines(ability)`) and
`research_line()` the research running in words ("" while none runs) and `research_fill()` its
meter's fill, the queue column's head's;
`toast_text()` the toast's text while it shows, `toast_rect()` its box on the screen (no rect while
hidden) and `toast_kind()` the kind of the last one.
`expedition_button()` is the Expedition button and `expedition_badge()` its badge's count ("" while
the badge is hidden); `train_button()` and `train_badge()` the same for Train (its count of what is
queued), and `bar_compact()` whether Build and Train are compact (**Info panel**). The Train
panel: `is_train_panel_open()` (open or opening), `train_tab()` the type shown, `train_tab_button(type)`
and `train_tab_locked(type)`, `train_notice()` a locked tab's words ("" while none shows),
`army_building()` the building the army panel acts on (0 on a locked tab), `train_choices()` the
chooser's buildings in its order, `train_choice(index)` a chip's button and `train_choice_text(index)`
its words, "Lv 10, 2 queued". The system map's own queries are under **System map**.
`MENU_OPEN_SECONDS` and `MENU_CLOSE_SECONDS` say how long to wait for a slide.
`shield_chip()` and `shield_text()` the shield's chip and its words; `raid_button()` the debug row's Raid me and `skip_war_button()` its Skip war.
`is_panel_open()` whether the build, army or settings panel, the Battle log, the defense report, the league or the alliance is open or opening. The
Battle log: `log_button()`, `is_log_open()` (open or opening) and `battle_log()`, the panel, whose own are
`rows()`, `card(index)`, `replay_button(index)`, `revenge_button(index)` (null for none), `loot_row(index)`, `loot_fits(index)` (inside the card's sides), `card_lines(index)` (every text on a card, in order),
`close_button()`, `is_empty()` and `strip()`. The settings:
`gear_button()`, `settings_open()`, `settings_values()` (`{"music", "sound"}`, 0 to 100, and
`"mute"`, as its controls show them), `music_slider()`, `sound_slider()`, `mute_button()` and
`settings_close_button()`.

## Messages

`show_message(text, kind, sound)` shows the toast, `kind` a `Hud.ToastKind` (`INFO` when none is
given), with its sound (**Sounds**). `queue_message(text, kind)` shows one once no other is up and the
HUD shows, for news nobody asked for: an attack settled as an expedition ends is told after the
expedition's own toast. Cut short, by a `show_message` or a battle that hides the HUD, it waits again and is
shown anew, so it is not lost. The toast is a yellow caption box (`ToastPanel`: a 4 px ink
border, a 6 px shadow, slanted -8 degrees) turned -1.5 degrees (`TOAST_TURN`), its words in Bangers 25
in ink (`ToastText`) after a 30 px mark for its kind (`TOAST_MARKS`, in the set's own colors): the
red disc with a paper "!" (`alert`) for a `REFUSAL`, the indigo disc with a paper "i" (`info`) for
`INFO`, the yellow star for a `REWARD`. It sits 96 px down (`TOAST_TOP`), clear of the top bar, and draws over the panels. While the
system map is open it shows in the map's header instead, so it never covers the header's controls,
the planets' labels or the sheet: the map gives it the header's room between the title and its first button
(`toast_zone_changed`, emitted when the header is laid out and again, with no area, when the map
closes) and `place_toast(zone)` centers it there, its line wrapping to the room's width when it
would run past it (`_wrap_toast`). There it never takes more than two lines: where its words would
wrap to a third, its type steps down from 25 to 21, then 17 px (`TOAST_SIZES`, the floor), its mark
with it, until they fit in two; only past 17 does it take a third. The header is 76 tall, room for a
toast of two lines at 25 px. Back on the base the toast is at its own size again.
`show_error(code)` shows `error_text(code)` as a refusal, the player-facing text for a `BaseState`
error code from `ERROR_TEXT`, or the code itself when there is none:

| Code | Text |
| --- | --- |
| `blocked` | That spot is taken |
| `limit_reached` | You've built the maximum for your Command Center level |
| `needs_command_center_level` | Upgrade your Command Center first |
| `no_free_builder` | All drones are busy |
| `insufficient_resources` | Not enough resources |
| `busy` | Already under construction |
| `max_level` | Already at max level |
| `unknown_unit` | Unknown unit |
| `not_a_producer` | This building does not train that |
| `bad_count` | Bad count |
| `needs_producer_level` | Needs a higher building level |
| `not_enough_housing` | Not enough room in the Hangars |
| `not_queued` | Nothing like that is queued |
| `needs_lab_level` | Needs a higher Research Lab |
| `bad_raid` | That battle does not add up |
| `not_enough_units` | Not enough units for that battle |
| `unknown_ability` | Unknown ability |
| `scan_cooldown` | The scanner is still cooling down |
| `bad_expedition` | That expedition does not add up |
| `not_enough_abilities` | Not enough abilities for that battle |
| `not_a_foundry` | This building does not make that |
| `needs_foundry_level` | Needs a higher Nanite Foundry |
| `not_enough_stock_room` | The Foundry's stock is full |

`research_error_text(code)` is the research panel's: `busy` there means the lab's one research
slot is taken, "Research already running"; any other code is `error_text(code)`.

`PlacementController.command_failed` is connected to `show_error`; the army's commands return
their error to `main.gd`, which toasts it as a refusal (**Army panel**; a research's in
`research_error_text`) and "Refunded" on a cancel, as information;
`_reset_base` shows "Base reset" and `_template_base` "Template base"; a Practice raid with no
units "Train some units first" (a refusal), and its end "Practice: nothing applied"
(`battle-view.md`); an expedition's Attack with no units the same "Train some units first", and its
end "Field cleared: N star(s)" or "Field still open", with a second line of what came home, "+N
metal, +M crystal", when anything did (`battle-view.md`, **Expeditions**), a reward when the field
was cleared or anything came home.
Amounts, costs and durations are formatted by `Format` (`input-camera.md`): a duration in seconds
under a minute ("45s"), minutes and seconds under an hour ("1m 15s"), hours and minutes under a
day ("18h 30m"), then days and hours ("2d 18h").
