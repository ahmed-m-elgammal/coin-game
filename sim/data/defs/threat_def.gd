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
@export var modifier: Modifier = null
## The enemy kind this tier introduces; empty for tier 0, which has the starting four.
@export var new_enemy: StringName = &""
@export var boss: StringName = &""
@export var gold_mult: float = 1.0
