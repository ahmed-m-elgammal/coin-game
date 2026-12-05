class_name BossDef
extends ContentDef
## A boss or mini boss (docs/ARCHITECTURE.md 5.7, docs/ASSETS.md 7). Eleven in the roster.

@export var tier: int = 0
@export var name_key: String = ""
@export var scene_path: String = ""
## 8 for the final boss, 3 for a mini boss.
@export var hp_mult: float = 3.0
@export var mechanic: Mechanic = null
