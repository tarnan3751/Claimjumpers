class_name RaidTarget
extends RefCounted
## One raid target as the raid screen shows it (docs/reference/hud.md, **Raid targets**): who it
## is, what it holds and where it lies in the system, whatever made it: an outpost of the sector
## (RaidTargets.of) or another player (RaidTargets.merge). It is presentation: nothing here is saved,
## and the screen changes nothing through it.

const OUTPOST := "outpost"
const PLAYER := "player"

## Stable within an epoch of one sector: "o:<sector seed>:<epoch>:<index>" for an outpost, so another
## sector (another base) at the same epoch never shares a target's id; "p:<user id>" for a player.
var id: String
var kind: String
## The sector's field index for an outpost, -1 otherwise.
var index: int = -1
## The colony's name, as the cards and the sheet show it: made from the seed for an outpost
## (RaidTargets.colony_name), the player's own for a player.
var name: String
## "Rival colony" for an outpost, "Player" for a player.
var owner: String
## The band's id: "easy", "even", "hard"; "" for a player.
var band: String
var cc: int
## A player's league points and tier, from their card; 0 for an outpost.
var points: int
var tier: int
## What a raid can take, by resource; a player's is known only once scouted (RaidTargets.loot_of).
var loot: Dictionary[String, int] = {}
## The field's seed: the planet's look, the outpost, the battle. A player's, made from the user id:
## the look of the planet's land alone.
var seed: int
## The hue (0 to 1) of a player's planet's ground (RaidTargets.merge); unused for an outpost.
var hue: float
var cleared: bool
## On the system's plane, in world units, the home planet at ZERO.
var place: Vector2
## The planet's, in world units.
var radius: float


## How far from its planet's center anything on it or round it reaches, world units.
func reach() -> float:
	if kind == PLAYER:
		return PlanetModels.player_reach(radius)
	return PlanetModels.target_reach(seed, radius)
