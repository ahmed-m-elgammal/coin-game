class_name Difficulty
extends Resource
## One difficulty's growth curve (docs/ARCHITECTURE.md 5.1, the port's per-difficulty table).
##
## The prototype splits health growth into three segments instead of one exponent, so the
## curve lives here per difficulty rather than as a single `hp_growth`.

@export var id: StringName = &""
@export var grow: float = 1.21
@export var mid: float = 1.2
@export var late: float = 1.22
## Multiplier on the wave count.
@export var count: float = 1.4
## Multiplier on the loot curve.
@export var loot: float = 0.9
## Castle health restored when a wave is cleared, as a fraction of max.
@export var clear_heal: float = 0.12
