class_name RaidTarget
extends RefCounted
## One raid target as the raid screen shows it (docs/reference/hud.md, **Raid targets**): who it
## is, what it holds and where it lies in the system, whatever made it. Today every target is an
## outpost of the sector (RaidTargets.of); in Milestone 3 a second provider adds players. It is
## presentation: nothing here is saved, and the screen changes nothing through it.

const OUTPOST := "outpost"
## Reserved for Milestone 3; nothing makes one yet.
const PLAYER := "player"

## Stable within an epoch of one sector: "o:<sector seed>:<epoch>:<index>" for an outpost, so another
## sector (another base) at the same epoch never shares a target's id.
var id: String
var kind: String
## The sector's field index for an outpost, -1 otherwise.
var index: int = -1
## The colony's name, as the cards and the sheet show it: made from the seed for an outpost
## (RaidTargets.colony_name), a player's colony's later.
var name: String
## "Rival colony" now, a player's name later.
var owner: String
## The band's id: "easy", "even", "hard".
var band: String
var cc: int
var loot: Dictionary[String, int] = {}
## The field's seed: the planet's look, the outpost, the battle.
var seed: int
var cleared: bool
## On the system's plane, in world units, the home planet at ZERO.
var place: Vector2
## The planet's, in world units.
var radius: float
