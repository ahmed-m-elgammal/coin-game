class_name SimAutopilot
extends RefCounted
## A scripted player for the bench, ported from the prototype's dev autopilot
## (`cheats.ts autopilotDir` and `sim.ts autoplay`) so a bench run can be compared with the
## prototype's own recorded medians. It reads the state and moves the player; it is never
## called by the game, only by `tools/bench_runner.gd`.
##
## Prototype rules, kept as they are:
## - walk to the enemy closest to the castle, and stop at 80% of sword range;
## - with no enemy alive, walk back to where the player starts and stop there;
## - collect every coin on the ground and every table instantly;
## - buy the cheapest plot it can afford, up to five times a tick, and leave a repair alone
##   until the castle is under 60% health.


## The card offer, the way the prototype's autoplay took it: the left card, no reroll. It
## calls `Cards.pick`, which is the same call the game's card sheet makes, so a bench run and
## a played run go through one offer path (T4.2).
static func resolve_offer(st: SimState) -> bool:
	if not st.offer_active:
		return false
	return Cards.pick(st, 0)


## Write the direction to walk this tick into `out` (out[0] = x, out[1] = y).
static func steer(st: SimState, out: PackedFloat64Array) -> void:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	var goal_x: float = 0.0
	var goal_y: float = 0.0
	var found: bool = false
	var best: float = INF
	for e in st.enemies:
		# the enemy nearest the castle is the one that gets there first
		var ddx: float = e.x - bal.base_x
		var ddy: float = e.y - bal.base_y
		var dd: float = ddx * ddx + ddy * ddy
		if dd < best:
			best = dd
			goal_x = e.x
			goal_y = e.y
			found = true
	var stop: float = 0.3
	if found:
		stop = bal.sword_range * 0.8
	else:
		goal_x = bal.player_start_x
		goal_y = bal.player_start_y
	var dx: float = goal_x - p.x
	var dy: float = goal_y - p.y
	var len: float = sqrt(dx * dx + dy * dy)
	if len < stop or len < 1e-9:
		out[0] = 0.0
		out[1] = 0.0
		return
	out[0] = dx / len
	out[1] = dy / len


## The economy half: coins off the ground and the tables, then the cheapest plot it can pay for.
## Runs after the seven systems, like the prototype's autoplay.
static func economy(st: SimState) -> void:
	# a case that isolated one tool is measuring that tool, so its player reaches for it before
	# it spends on pads; every other run buys tools at the end of the tick (see _buy_tools)
	if st.tools_explicit:
		_buy_tools(st)
	var p: SimState.PlayerState = st.player
	for c in st.drops:
		if c.z <= 0.0 and not c.taken:
			c.taken = true
			p.coins += c.worth
			st.stats.add_earned("ground", c.worth)
	for b in st.buildings:
		if b.table > 0.0:
			p.coins += b.table
			st.stats.add_earned("table", b.table)
			b.table = 0.0
	for n in range(5):
		var best_pad: SimState.PadState = null
		var best_left: float = INF
		for pad in st.pads:
			if not pad.active or pad.done or pad.cool > 0.0:
				continue
			if pad.kind == &"repair" and st.base_hp > st.base_max * 0.6:
				continue
			var left: float = pad.cost - pad.paid
			if left <= p.coins and left < best_left:
				best_left = left
				best_pad = pad
		if best_pad == null:
			break
		p.coins -= best_left
		st.stats.add_spent(String(best_pad.kind), best_left)
		best_pad.paid = best_pad.cost
		PlayerSim.complete_pad(st, best_pad)
	_buy_tools(st)


## The bench's player buys tools too: the spend share the bible caps at 8% has to be provable, and
## a run that never buys one proves nothing (T10.1). It buys whatever it can afford, in data
## order, once per tick, until the charges are gone.
##
## A case that measures a tool's *effect* asks for the other half of a player's judgement: it
## presses only when the press would land (`Tools.would_land`), because a freeze, a wall, a burst
## and a truce are instants the player times, and one spent on an empty field leaves the run
## nothing to measure. The price band cases keep the immediate press, so their band still reads
## the charge being taken as soon as the run can afford it (T10.2).
static func _buy_tools(st: SimState) -> void:
	for id in st.tool_defs:
		var tool: ToolDef = st.tool_defs[id] as ToolDef
		if not Tools.can_buy(st, tool):
			continue
		if st.tools_useful and not Tools.would_land(st, tool):
			continue
		Tools.buy(st, tool)
