class_name ToolRow
extends RefCounted
## T10.1: the plain view hook for the tool button row.
##
## The row is data (`Tools.row`): which tools, what each costs now, what charges are left and
## whether a press would land. This turns each entry into the words a button shows and the one
## call a press makes, and draws nothing. The HUD work owns the pixels, the layout and the button
## states; this is the seam it calls, so neither side has to know the other's numbers.

## One entry per tool the run may buy, ready for a view to put on a button.
static func entries(st: SimState) -> Array:
	var out: Array = []
	for b in Tools.row(st):
		var id: StringName = StringName(String(b["id"]))
		out.append({
			"id": id,
			"label": Loc.key(String(b["name_key"])),
			"desc": Loc.key(String(b["desc_key"])),
			"price": Loc.num(float(b["price"])),
			"charges": int(b["charges"]),
			"enabled": bool(b["enabled"]),
			"timer": float(b["timer"]),
			"press": func() -> bool: return Tools.buy(st, st.tool_defs.get(id) as ToolDef),
		})
	return out
