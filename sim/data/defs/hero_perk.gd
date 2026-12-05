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
	## The Ranger's volley, params [arrows, radius in tiles]: one arrow at each of the nearest
	## enemies inside the radius, up to the arrow count.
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
	## The Tinker's repair pulse. On the signature, params are
	## [pad time share, payment rate multiplier, pad cost share, repair interval, repair share];
	## on the level 4 passive, [pad time share, repair share] replace the first and last.
	REPAIR_PULSE,
	## The Tinker's level 7 rule, params [every N waves, trap damage multiplier].
	TRAP_PAD,
	## The Bannerlord's tower aura, params [damage multiplier, radius in tiles].
	TOWER_AURA,
	## The Alchemist's potion cycle, params [every Nth flask, heal share, freeze seconds,
	## freeze radius]. FALCON below is the Falconer's, params [dps, mark bonus, marked targets].
	POTION,
	## The Necromancer's skeletons, params [kills per skeleton, cap, hp, dps].
	SKELETONS,
}

@export var kind: Kind = Kind.NONE
@export var value: float = 0.0
@export var radius: float = 0.0
@export var duration: float = 0.0
## The extra numbers a mechanic needs beyond value, radius and duration, in the order the kind's
## comment states them. A kind reads only its own indices, so a short array is a neutral
## mechanic and never an error.
@export var params: PackedFloat64Array = PackedFloat64Array()
## The cue the level 7 active plays when it fires. The signature and the passive leave it
## empty: a signature is its weapon and the passive has no moment of its own.
@export var sfx: StringName = &""
