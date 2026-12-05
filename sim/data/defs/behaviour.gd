class_name Behaviour
extends Resource
## One mechanic an enemy kind carries (docs/ARCHITECTURE.md 5.6).
##
## Seven kinds cover the twelve enemies. The consumer branches on `kind`, never on the
## enemy's id, so a new enemy with an existing mechanic is a data file (agents.md 1.2).

enum Kind {
	HEAL_AURA,
	RAISE_DEAD,
	SUBMERGE,
	DISABLE_TOWER,
	LEECH,
	DIVE_TOWER,
	SLOW_IMMUNE,
}

@export var kind: Kind = Kind.HEAL_AURA
@export var value: float = 0.0
@export var interval: float = 0.0
@export var duration: float = 0.0
@export var radius: float = 0.0
@export var cap: float = 0.0
