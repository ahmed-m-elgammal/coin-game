class_name ThreatDef
extends ContentDef
## One threat tier (docs/ARCHITECTURE.md 5.10). The registry keys these by `tier`, not by id.
##
## The id is the file stem, `tier_<nn>`, because the lookup everyone uses is the integer.

@export var tier: int = 0
@export var name_key: String = ""
## Health-equivalent multiplier: 1.00, 1.11, 1.22, 1.35, 1.42, 1.50, 1.73, 1.87, 2.01,
## 2.12, 2.33. Non-decreasing with tier (V19).
@export var m_t: float = 1.0
## Everything this tier changes, one row per kind (bible 1.3: a tier is a modifier, a new enemy
## and a boss mechanic). A tier that changes two things, which most of the ladder does, states
## two rows; `ThreatMods` folds them into the numbers the run reads.
@export var modifiers: Array[Modifier] = []
## The older single slot, kept because every tier file written before a tier could state two
## rows uses it. `ThreatMods.from_def` reads it first and then `modifiers`, so a file that
## states only this one keeps working and a file that states both gets both.
@export var modifier: Modifier = null
## The enemy kind this tier introduces; empty for tier 0, which has the starting four.
@export var new_enemy: StringName = &""
@export var boss: StringName = &""
@export var gold_mult: float = 1.0
