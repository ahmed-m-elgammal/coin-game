class_name HeroPerk
extends Resource
## The level 4 passive and the level 7 active of a hero (docs/ARCHITECTURE.md 5.5).
##
## A perk kind that does not exist yet is a schema change, not a new branch: add the member,
## add the consumer in exactly one system, add the validation, record it in the changelog
## (agents.md 2.2).

enum Kind {
	NONE,
	HEAL,
	RALLY,
	DASH,
	WHIRLWIND,
	VOLLEY,
	FALCON,
	BOMB,
	FREEZE,
	SLOW_AURA,
	REVIVE,
	## The first hit on a full health enemy lands for value more (Rogue, level 4).
	OPENING_STRIKE,
	## The hero's own cleave reaches value further out (Warden, level 4).
	CLEAVE,
}

@export var kind: Kind = Kind.NONE
@export var value: float = 0.0
@export var radius: float = 0.0
@export var duration: float = 0.0
