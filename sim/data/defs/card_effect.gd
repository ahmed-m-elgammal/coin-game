class_name CardEffect
extends Resource
## One thing a card does, as a field from the effect registry (docs/ARCHITECTURE.md 5.3, 5.4).
##
## `field` must exist in sim/data/effect_fields.gd and `mode` must be the mode that field
## declares (V5). Values are per stack: a card with max_stacks 3 at level 7 gives three times
## `l7` (agents.md 1.4).
##
## The enum order is the value written in a .tres file, so it does not change: `mode = 0` is
## a multiplier, which is what every card in the worked example uses.

enum Mode {
	MUL,       ## multiply the value: 0.20 is +20%
	ADD,       ## add to the value, in the field's unit
	FLAG,      ## switch the field on; l1 and l7 are read as 0 or 1
	FLAG_ADD,  ## switch it on and add the amount (second_wind, burrow_reveal)
	CUSTOM,    ## the card's own curve; the consumer reads l1 and l7 directly
}

@export var field: StringName = &""
@export var mode: Mode = Mode.MUL
@export var l1: float = 0.0
@export var l7: float = 0.0
