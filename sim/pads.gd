class_name Pads
extends RefCounted
## What a plot costs (ARCHITECTURE 5.1, agents.md 1.5).
##
## Two card fields scale prices, `pad_cost` (build plots and repeatable plots) and
## `upgrade_cost` (a tower's upgrade plot), and the combined floor in `Caps.cost_floor` stops
## a levelled economy deck from building the ring for nothing. Both the multipliers and the
## floor are applied here, once, because this is the only place a price is worked out: a
## system that needs a plot's price calls this and never scales the number itself.
##
## The floor is a share of the *undiscounted* price, so it holds at every repeat of a plot and
## not only on the first one. That is why a plot keeps its list price as well as its price.

## The price of a plot whose undiscounted price is `list_cost`. An upgrade plot takes the
## `upgrade_cost` field, everything else takes `pad_cost`; the tier's own price multiplier
## (Modifier.COST, the Tax Collector tier) lands on the same number, and the floor is measured
## against the undiscounted price.
static func cost_of(st: SimState, list_cost: float, upgrade: bool = false) -> float:
	var field: StringName = &"upgrade_cost" if upgrade else &"pad_cost"
	var price: float = list_cost * st.mods.get_field(field) * HeroPerks.pad_cost_mult(st) * st.threat.cost
	if st.bal == null or st.bal.caps == null:
		return price
	return maxf(price, list_cost * st.bal.caps.cost_floor)
