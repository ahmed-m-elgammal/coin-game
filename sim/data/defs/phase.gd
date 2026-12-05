class_name Phase
extends Resource
## One stage of a boss whose mechanic is `phases` (docs/ARCHITECTURE.md 5.7).

## Health fraction this phase starts at: 0.66 is the phase that begins at two thirds.
@export var at: float = 1.0
@export var hp_mult: float = 1.0
@export var speed_mult: float = 1.0
@export var damage_mult: float = 1.0
