<p align="center">
  <img src="docs/media/logo.svg" alt="Claimjumpers" width="560">
</p>

Claimjumpers is a base-building game for iOS and Android in the style of Clash of Clans, with a
comic book look. You build a base and an army on a frontier planet, then raid rival colonies for
their resources.

![A battle against a rival colony](docs/media/raid.gif)

It's still in development and isn't in the app stores yet.

## Base building

![A base at Command Center 10](docs/media/colony.gif)

You start with a Command Center and a Drone Bay. Extractors and harvesters produce metal and
crystal, which you spend on new buildings and upgrades. Drones do the construction, and each one
can only work on one building at a time.

Build times go from ten seconds for the first extractor to almost three days for the last Command
Center upgrade. Timers and production keep running while the game is closed.

Upgrading the Command Center unlocks new buildings. There are 33 building types and ten Command
Center levels. Antimatter is a third resource that unlocks at level 4.

![The build menu on a new base](docs/media/build-menu.jpg)

## Army

![Training units at the Cadet Academy](docs/media/army.jpg)

There are eleven unit types. You train them in buildings like the Cadet Academy and the Fabricator,
and upgrade them in the Research Lab. Hangars limit how big your army can be.

Some units go for specific buildings first. For example, Breachers attack walls and Dune Runners
attack resource buildings.

The Nanite Foundry makes abilities you can use in a battle, like the Orbital Strike.

## Expeditions

![The sector map](docs/media/sector-map.jpg)

The Expedition button opens the sector map, where you pick a rival colony to attack. Scanning finds
six colonies at different difficulty levels. Each one shows its layout and how much loot it has.

The colonies are generated based on your Command Center level. You can scan for new ones every
three hours.

## Battles

![The result of a three-star battle](docs/media/victory.jpg)

A battle lasts three minutes. You choose where to deploy your units and when to use abilities.
After that, the units move and attack on their own. The colony defends itself with turrets and
traps.

You get one star for destroying half the colony, one for destroying the Command Center, and one
for destroying everything. You only get loot from buildings you destroy. Units you deploy are used
up, even if you win.

## Art style

![Turrets up close](docs/media/turrets.jpg)

The game is drawn like a comic book, with ink outlines and flat shading. The models, textures and
sound effects are all generated in code. The only outside assets are the fonts and the music.

## Status

You can play the single-player game from a new base up to Command Center 10. Online play isn't
built yet. The plan is to add accounts and attacks on other players' bases first, then alliances.

## Running it

1. Install [Godot 4.7](https://godotengine.org/download) (the standard build, not .NET).
2. Open this folder in Godot, or run it from a terminal:
   ```
   export GODOT=/Applications/Godot.app/Contents/MacOS/Godot   # macOS path
   $GODOT --path .
   ```

In a debug build, everything is free and builds take one second. To play with the real costs and
timers:

```
$GODOT --path . -- --no-cheats
```

Debug builds also have Reset base, Template base and Practice raid buttons. The save file is
`user://base.json`.

## Controls

In the base:

| Action | Phone | Desktop |
|---|---|---|
| Pan | drag the ground | click-drag the ground |
| Zoom | pinch | scroll wheel / trackpad pinch |
| Select | tap a building | click a building |
| Move | drag the selected building | same |
| Build | tap a build button, drag the ghost, tap Place | same |

In a battle:

| Action | Phone | Desktop |
|---|---|---|
| Deploy one unit | pick a unit card, tap the ground | pick a unit card, click the ground |
| Deploy a line of units | pick a unit card, drag across the ground | same |
| Use an ability | pick an ability card, tap the target | pick an ability card, click the target |
| Pan and zoom | two-finger drag, pinch | scroll wheel / trackpad pinch |

Units can't be dropped inside the red zone around the enemy base.

## Development

The game is made with Godot 4.7 and written in statically typed GDScript, with no addons.

```
tools/run_tests.sh     # the tests
tools/gates.sh         # import, tests, compile check, headless boot
```

The game design is in `docs/vision.md`, and the code is documented in `docs/reference/`.

## Credits

The fonts are Bangers and Lilita One (SIL Open Font License, see `assets/fonts/`). The music is
"Gravity Turn" by Vitalezzz (CC0, see `assets/audio/music/LICENSES.md`).
