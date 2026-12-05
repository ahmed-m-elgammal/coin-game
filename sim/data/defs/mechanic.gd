class_name Mechanic
extends Resource
## What a boss does beyond walking at the castle (docs/ARCHITECTURE.md 5.7).
## Ten kinds cover the eleven bosses.

enum Kind {
	AURA,
	SHIELD_WHILE,
	ARMOUR,
	RAISE,
	DIVE,
	SUBMERGE,
	SAPPER_PAIRS,
	DISABLE_TOWERS,
	DRAIN,
	PHASES,
}

@export var kind: Kind = Kind.AURA
@export var value: float = 0.0
@export var interval: float = 0.0
@export var duration: float = 0.0
@export var radius: float = 0.0
## The second number of a kind that needs two: the aura's damage bonus (`value` is its speed
## bonus, +25% and +15% at tier 0).
@export var value2: float = 0.0
@export var phases: Array[Phase] = []
