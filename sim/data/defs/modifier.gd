class_name Modifier
extends Resource
## The one thing a threat tier changes (docs/ARCHITECTURE.md 5.10).

enum Kind {
	LOOT,
	HP,
	COUNT,
	SPEED,
	CASTLE,
	COST,
	MAGE,
	ELITE,
	OFFERS,
	BOSS,
}

@export var kind: Kind = Kind.HP
@export var value: float = 1.0
## What the value applies to, for the kinds that need to name a thing.
@export var target: StringName = &""
