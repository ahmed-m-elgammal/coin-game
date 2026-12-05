class_name ToolEffect
extends Resource
## What a tool does, at level 1 and level 7 (docs/ARCHITECTURE.md 5.9).
## Eight kinds cover the eight tools.

enum Kind {
	HEAL,
	FREEZE,
	RALLY,
	BARRICADE,
	BLAST,
	VOLLEY,
	CONSCRIPT,
	TRUCE,
}

@export var kind: Kind = Kind.HEAL
@export var magnitude_l1: float = 0.0
@export var magnitude_l7: float = 0.0
@export var duration_l1: float = 0.0
@export var duration_l7: float = 0.0
