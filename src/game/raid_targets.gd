class_name RaidTargets
extends RefCounted
## The raid targets of a base (docs/reference/hud.md, **Raid targets**): the list the raid screen
## draws, which does not know where its entries come from. Today the one provider is the sector:
## a target per field, an outpost, in field-index order, from its summary (OutpostGenerator.summary,
## no layout). A pure static function of the catalog and the state, with no node access.

## The home planet's radius, in world units.
const HOME_RADIUS := 1.0
## No planet's far edge lies beyond it.
const SYSTEM_RADIUS := 10.0
## Every outpost's colony and owner, as the cards have always shown them.
const OUTPOST_NAME := "Rival colony"


## The targets of `state`'s sector, a fresh list each call: an outpost per field, in field-index
## order; none for a catalog with no expedition.
static func of(catalog: Catalog, state: BaseState) -> Array[RaidTarget]:
	var targets: Array[RaidTarget] = []
	var sector := state.sector
	for index: int in catalog.expedition_field_count():
		var summary := OutpostGenerator.summary(catalog, sector, index)
		var target := RaidTarget.new()
		target.id = "o:%d:%d" % [sector.epoch, index]
		target.kind = RaidTarget.OUTPOST
		target.index = index
		target.name = OUTPOST_NAME
		target.owner = OUTPOST_NAME
		target.band = str(summary["band"])
		target.cc = int(summary["cc"])
		var loot: Dictionary = summary["loot"]
		for res: String in loot:
			target.loot[res] = int(loot[res])
		target.seed = int(summary["seed"])
		target.cleared = sector.is_cleared(index)
		targets.append(target)
	return targets
