class_name Tools
extends RefCounted
## Tool prices, and the ceiling on what a run may spend on them (ARCHITECTURE 5.2, 5.9).
##
## T8.1 owns the two functions here that a card and a cap need: `price_of` is the one reader
## of the `tool_cost` field (Thrift), and `within_spend_share` is the one place
## `Caps.tool_spend_share` is enforced. T10.1 added the rest of the framework around them: the
## charges a run gets, `buy` as the one way a charge is bought and its effect lands, the timers
## those effects run on, `row` as the button row in data, and `within_spend_share` read off a
## real run by the bench's share assertion.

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


## The charges this run has left for one tool. A tool the run was not given reads 0.
static func charges_of(st: SimState, def: ToolDef) -> int:
	if def == null:
		return 0
	return int(st.tool_charges.get(def.id, 0))


## Fills a fresh run's tools: one entry per tool in data, with its own charges, and nothing
## carried over. Called once from `Sim.create`, so a second run starts full again.
## The threat tier this run plays at: what an `unlock_tier` is compared against. A run with no
## ThreatDef (a bare test run) reads 0, the tier every run starts at.
static func run_tier(st: SimState) -> int:
	return st.threat_def.tier if st.threat_def != null else 0


## Whether this run may buy this tool at all: `unlock_tier` -1 is always, and anything above the
## run's tier is content for a tier the run is not playing (bible 4.2).
static func unlocked_for(st: SimState, def: ToolDef) -> bool:
	if def == null:
		return false
	if def.unlock_tier < 0:
		return true
	return def.unlock_tier <= run_tier(st)


static func fill_charges(st: SimState, data: DataRegistry, only: Array = []) -> void:
	st.tool_charges.clear()
	st.tool_timers.clear()
	st.tool_defs.clear()
	if data == null:
		return
	for id in data.tools:
		var def: ToolDef = data.tools[id] as ToolDef
		if def == null:
			continue
		# a run given a short list buys only those: the bench isolates one tool at a time to
		# read its own price band, because five tools at once cannot each be inside a cap the
		# whole lot has to share (T10.2)
		if not only.is_empty():
			if not only.has(def.id):
				continue
		elif not unlocked_for(st, def):
			# a tool gated behind a tier this run is not playing stays out of the row (bible 4.2)
			continue
		st.tool_defs[def.id] = def
		st.tool_charges[def.id] = maxi(0, def.charges)


## What the run has spent on tools so far, and what it has earned: the ceiling is a share of
## income, not of what is left in the purse.
static func spent_on_tools(st: SimState) -> float:
	return float(st.stats.spent.get("tool", 0.0))


static func income_of(st: SimState) -> float:
	var total: float = 0.0
	for k in st.stats.earned:
		total += float(st.stats.earned[k])
	return total


## A kind this build can land. The other six arrive with the tools that name them (T10.2), and
## until then `can_buy` refuses them rather than taking the coins for nothing.
static func can_apply(def: ToolDef) -> bool:
	if def == null or def.effect == null:
		return false
	match def.effect.kind:
		ToolEffect.Kind.HEAL, ToolEffect.Kind.FREEZE, ToolEffect.Kind.BLAST, \
		ToolEffect.Kind.BARRICADE, ToolEffect.Kind.CONSCRIPT, ToolEffect.Kind.TRUCE:
			return true
	return false


## Whether one charge can be bought right now: charges left, coins to cover the price, and the
## run's tool spend still inside its ceiling after this one.
static func can_buy(st: SimState, def: ToolDef) -> bool:
	if def == null or st.player == null or not can_apply(def):
		return false
	if charges_of(st, def) <= 0:
		return false
	var price: float = price_of(st, def)
	if price > st.player.coins:
		return false
	return within_spend_share(st.bal, spent_on_tools(st) + price, income_of(st))


## Whether a press of this tool would do what the tool says it does, right now: something inside
## the freeze's radius, something inside the blast, a body the wall would be in the way of, room
## under `conscript_max` for a peon, an enemy already at the gate for a truce, a castle with a
## scratch on it for a heal. Every test is the effect's own radius or the rule the effect lands
## on, so nothing here is a number of its own. The bench player presses a tool only when this is
## true, which is how a player uses an instant, and the only way a run can show what the press
## did (T10.2).
static func would_land(st: SimState, def: ToolDef) -> bool:
	if def == null or def.effect == null or st.player == null:
		return false
	var e: ToolEffect = def.effect
	var level7: bool = st.hero_level >= st.bal.hero_active_level
	var magnitude: float = e.magnitude_l7 if level7 else e.magnitude_l1
	match e.kind:
		ToolEffect.Kind.HEAL:
			return st.base_hp < st.base_max
		ToolEffect.Kind.FREEZE, ToolEffect.Kind.BARRICADE:
			# both land on whatever stands inside their own radius of the player
			for enemy in st.enemies:
				if SimCollision.dist(enemy.x, enemy.y, st.player.x, st.player.y) <= magnitude:
					return true
			return false
		ToolEffect.Kind.BLAST:
			for enemy in st.enemies:
				if SimCollision.dist(enemy.x, enemy.y, st.player.x, st.player.y) <= st.bal.tool_blast_radius:
					return true
			return false
		ToolEffect.Kind.CONSCRIPT:
			var have: int = 0
			for h in st.helpers:
				if h.kind == &"peon" and h.conscripted:
					have += 1
			return have < st.bal.conscript_max
		ToolEffect.Kind.TRUCE:
			# the gate is worth shutting when somebody is already at it, which is the test the
			# enemy's own swing makes; a burrower waiting under the ground is not
			for enemy in st.enemies:
				if enemy.submerged:
					continue
				var box: float = maxf(absf(enemy.x - st.bal.base_x), absf(enemy.y - st.bal.base_y))
				if box < st.bal.castle_half + enemy.r + st.bal.enemy_castle_pad:
					return true
			return false
	return false


## Buys one charge: the coins leave, the charge is spent, the effect lands, and the spend is
## recorded under "tool" so the bench can assert the share. False when it cannot be bought.
static func buy(st: SimState, def: ToolDef) -> bool:
	if not can_buy(st, def):
		return false
	var price: float = price_of(st, def)
	st.player.coins -= price
	st.stats.add_spent("tool", price)
	st.tool_charges[def.id] = charges_of(st, def) - 1
	apply(st, def)
	return true


## The tool's effect, once, at the strength the hero's level unlocks: magnitude and duration are
## the effect's own level 1 or level 7 numbers, the same way a perk's are.
static func apply(st: SimState, def: ToolDef) -> void:
	var e: ToolEffect = def.effect
	var level7: bool = st.hero_level >= st.bal.hero_active_level
	var magnitude: float = e.magnitude_l7 if level7 else e.magnitude_l1
	var duration: float = e.duration_l7 if level7 else e.duration_l1
	match e.kind:
		ToolEffect.Kind.HEAL:
			st.base_hp = minf(st.base_max, st.base_hp + st.base_max * magnitude)
		ToolEffect.Kind.FREEZE:
			for enemy in st.enemies:
				if SimCollision.dist(enemy.x, enemy.y, st.player.x, st.player.y) <= magnitude:
					enemy.freeze_t = maxf(enemy.freeze_t, duration)
					# the enemy this charge held still: the number the Frost Flask case reads, and
					# 0 on a run that never bought the tool (T10.2)
					st.stats.frozen += 1
		ToolEffect.Kind.BLAST:
			# the keg bursts where the player stands: every enemy inside the blast radius takes
			# the effect's own damage through the one damage path, so armour and kills count
			var blast: float = st.bal.tool_blast_radius
			for enemy in st.enemies.duplicate():
				if SimCollision.dist(enemy.x, enemy.y, st.player.x, st.player.y) <= blast:
					# what the burst took off it, as the damage path reports it, so the counter is
					# the damage that landed and not the damage that was aimed (T10.2)
					st.stats.keg_damage += Enemies.damage_enemy(st, enemy, magnitude, null, "tool")
		ToolEffect.Kind.BARRICADE:
			# a ring of solid the enemies have to walk around, for as long as the effect says;
			# it goes into `solids`, so every body avoids it through the one collision path
			var wall: SimState.SolidState = SimState.SolidState.new()
			wall.x = st.player.x
			wall.y = st.player.y
			wall.r = magnitude
			st.solids.append(wall)
			st.tool_solids.append({"solid": wall, "left": duration})
		ToolEffect.Kind.CONSCRIPT:
			st.stats.peons_raised += Helpers.conscript(st, int(round(magnitude)))
		ToolEffect.Kind.TRUCE:
			st.truce_t = maxf(st.truce_t, duration)
	if duration > 0.0:
		st.tool_timers[def.id] = duration


## Takes each barricade's clock down and lifts the ones whose time is up out of `solids`, so a
## wall is the only thing that ever leaves the field on its own.
static func _tick_solids(st: SimState, dt: float) -> void:
	if st.tool_solids.is_empty():
		return
	var keep: Array = []
	for b in st.tool_solids:
		var left: float = float(b["left"]) - dt
		if left > 0.0:
			b["left"] = left
			keep.append(b)
			continue
		st.solids.erase(b["solid"])
	st.tool_solids = keep


## The tool button row, as data: one entry per tool the run may buy, in data order, carrying the
## price it costs now, the charges it has left and whether a press would land. The view draws
## these and decides nothing itself; the HUD work owns the pixels and the button states (T10.1).
static func row(st: SimState) -> Array:
	var out: Array = []
	for id in st.tool_defs:
		var def: ToolDef = st.tool_defs[id] as ToolDef
		if def == null:
			continue
		out.append({
			"id": def.id,
			"name_key": def.name_key,
			"desc_key": def.desc_key,
			"price": price_of(st, def),
			"charges": charges_of(st, def),
			"enabled": can_buy(st, def),
			"timer": float(st.tool_timers.get(def.id, 0.0)),
		})
	return out


## Ticks each tool's own timer down, on the step's clock and nowhere else.
static func tick(st: SimState, dt: float) -> void:
	st.truce_t = maxf(0.0, st.truce_t - dt)
	_tick_solids(st, dt)
	if st.tool_timers.is_empty():
		return
	for id in st.tool_timers.keys():
		var left: float = float(st.tool_timers[id]) - dt
		if left <= 0.0:
			st.tool_timers.erase(id)
		else:
			st.tool_timers[id] = left
