class_name CardDef
extends ContentDef
## A card (docs/ARCHITECTURE.md 5.3). Adding one is a data file, two translation rows, an
## icon and a bench case, and touches no .gd file (agents.md 2.1, ARCHITECTURE 9).

enum Family {
	ARCHERY,
	SIEGE,
	HERO,
	CASTLE,
	ECONOMY,
	HELPERS,
	COUNTERS,
	RISK,
}

enum Rarity {
	COMMON,
	RARE,
	EPIC,
}

enum LevelScaling {
	STANDARD,  ## l7 is l1 * (1 + level_step * (level_max - 1)); V4 checks it
	CUSTOM,    ## the six reworked cards: l7 is whatever the designer wrote
}

@export var family: Family = Family.ARCHERY
@export var rarity: Rarity = Rarity.COMMON
@export var max_stacks: int = 1
## -1 for the starting deck, else the tier whose clear unlocks the card.
@export var unlock_tier: int = -1
@export var name_key: String = ""
@export var desc_key: String = ""
@export var icon_path: String = ""
@export var level_scaling: LevelScaling = LevelScaling.STANDARD
@export var effects: Array[CardEffect] = []
## Unlock predicates, checked against the closed list in sim/data/predicates.gd (V17).
@export var requires: Array[StringName] = []
@export var bench_case: String = ""
