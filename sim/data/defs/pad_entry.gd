class_name PadEntry
extends Resource
## One plot in a pad ring (docs/ARCHITECTURE.md 5.10).
##
## The port's ring has seven kinds: a build plot raises a fixed tower, an upgrade plot levels
## the tower beside it, power repairs the castle, forge raises the tower multiplier, and
## kennel and peon bring a helper. Pads 1 to 10 keep fixed tower types; the rest are generic
## build plots (redesign 3.1).
##
## `x` and `y` are separate floats, not a Vector2: the simulation works in doubles and a
## Vector2 is single precision, which would move a pad by a fraction of a tile.

enum Kind {
	BUILD,
	UPGRADE,
	POWER,
	REPAIR,
	FORGE,
	KENNEL,
	PEON,
}

enum HelperKind {
	NONE,
	DOG,
	PEON,
}

@export var index: int = 0
@export var kind: Kind = Kind.BUILD
## For a build plot, the tower it raises.
@export var tower_id: StringName = &""
## For a kennel or a hut, the helper it brings.
@export var helper_kind: HelperKind = HelperKind.NONE
@export var x: float = 0.0
@export var y: float = 0.0
@export var cost: float = 0.0
## The wave that unlocks the plot.
@export var unlock: int = 0
@export var repeat: bool = false
@export var repeat_cost_mult: float = 1.7
## Reserved for the unlock rules that are not a wave number yet.
@export var unlock_rule: StringName = &""
@export var unlock_value: int = 0


## The plot's kind as the state records it: `build`, `power`, `kennel` and the rest. The enum
## member's own name, lowercased, so the string is not typed twice.
func kind_id() -> StringName:
	return StringName(Kind.keys()[kind].to_lower())


## The helper this plot brings, or &"" for a plot that brings none.
func helper_id() -> StringName:
	if helper_kind == HelperKind.NONE:
		return &""
	return StringName(HelperKind.keys()[helper_kind].to_lower())
