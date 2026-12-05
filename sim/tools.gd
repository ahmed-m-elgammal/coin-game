class_name Tools
extends RefCounted
## Tool prices, and the ceiling on what a run may spend on them (ARCHITECTURE 5.2, 5.9).
##
## T8.1 owns the two functions here that a card and a cap need: `price_of` is the one reader
## of the `tool_cost` field (Thrift), and `within_spend_share` is the one place
## `Caps.tool_spend_share` is enforced. The rest of the tool framework, the charges per run,
## the button row, the timers and the bench assertion that calls the ceiling, is T10.1.

## What one charge of a tool costs at this point in the run: its own price curve, moved by the
## deck's `tool_cost` multiplier. The curve is the tool's data; nothing here invents a number.
static func price_of(st: SimState, def: ToolDef) -> float:
	if def == null:
		return 0.0
	var price: float = float(def.price_base) + float(def.price_per_wave) * float(maxi(0, st.wave))
	return maxf(0.0, price * st.mods.get_field(&"tool_cost"))


## The most a run may spend on tools: `Caps.tool_spend_share` of the income it earned.
static func spend_ceiling(bal: Balance, income: float) -> float:
	if bal == null or bal.caps == null:
		return INF
	return income * bal.caps.tool_spend_share


## True when a run's tool spend is inside its ceiling. The bench asserts this; nothing in the
## step calls it, because a run that has already spent cannot un-spend.
static func within_spend_share(bal: Balance, spent: float, income: float) -> bool:
	return spent <= spend_ceiling(bal, income)
