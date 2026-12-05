extends SceneTree
## coinkeep T10.1: the tool framework.
##
## Usage:  godot --headless --script tests/test_tools.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## The claims, in the order the task states them:
##
##   charges   a run starts with each tool's own charge count, the count is spent by buying, and
##             the next run fills it again from data instead of carrying the empty one over.
##   price     one charge costs the tool's own curve, price_base + price_per_wave x the wave, and
##             the deck's tool_cost multiplier moves it, with nothing invented here.
##   spend     a buy takes the coins, takes one charge, records the spend under "tool", and is
##             refused once the charges are gone.
##   ceiling   no buy is allowed that would take the run past 8% of its income, whatever the
##             purse holds; a run with no income cannot buy at all.
##   effect    a bought charge lands its effect at the hero's level: the heal is the effect's
##             share of the castle, the freeze holds what stands inside its radius and nothing
##             outside it, and level 7 uses the level 7 numbers.
##   timer     a timed tool's timer starts at its duration, runs on the step's clock and expires.
##   kinds     a kind this build cannot land is refused rather than sold for nothing.

const DT := 1.0 / 60.0

var problems: Array[String] = []
var checks: int = 0
var reg: DataRegistry = null
var bal: Balance = null


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_tools: coinkeep T10.1 tool framework")
	reg = Sim.catalog()
	if reg == null or not reg.is_frozen() or reg.balance == null:
		print("test_tools: RESULT: SKIP (the catalog did not load)")
		return 2
	bal = reg.balance

	_charges()
	_unlocks()
	_price()
	_spend()
	_ceiling()
	_effect()
	_timer()
	_row()
	_kinds()
	_blast()
	_barricade()
	_conscript()
	_truce()

	for p in problems:
		print("test_tools: FAIL: %s" % p)
	print("test_tools: %d checks, %d failed" % [checks, problems.size()])
	print("test_tools: RESULT: %s" % ("PASS" if problems.is_empty() else "FAIL"))
	return 0 if problems.is_empty() else 1


## A run to buy tools in, with nothing else going on.
func _sim(hero_level: int = 1) -> SimState:
	var st: SimState = Sim.create(7, 0, [], bal, &"normal", &"threat", reg, {}, &"", hero_level)
	st.enemies.clear()
	st.player.coins = 0.0
	# the tests hand their own tools over, so the run starts with none of data's
	st.tool_charges.clear()
	st.tool_timers.clear()
	st.tool_defs.clear()
	return st


## A tool with its own numbers, handed to a run the way data hands it over.
func _tool(id: StringName, kind: int, charges: int = 2, base: float = 10.0, per_wave: float = 5.0) -> ToolDef:
	var def: ToolDef = ToolDef.new()
	def.id = id
	def.name_key = &"tool_%s" % id
	def.charges = charges
	def.price_base = base
	def.price_per_wave = per_wave
	def.effect = ToolEffect.new()
	def.effect.kind = kind
	def.effect.magnitude_l1 = 0.2
	def.effect.magnitude_l7 = 0.3
	def.effect.duration_l1 = 2.0
	def.effect.duration_l7 = 3.2
	return def


## A registry holding just these tools, which is all `fill_charges` reads.
func _registry(tools: Array) -> DataRegistry:
	var r: DataRegistry = DataRegistry.new()
	for t in tools:
		r.tools[t.id] = t
	return r


func _give(st: SimState, def: ToolDef) -> void:
	st.tool_defs[def.id] = def
	st.tool_charges[def.id] = def.charges


## The run earns, so the ceiling is a real number and the purse can cover a price.
func _earn(st: SimState, amount: float) -> void:
	st.stats.add_earned("ground", amount)
	st.player.coins = maxf(st.player.coins, amount)


func _enemy(st: SimState, dist: float) -> SimState.EnemyState:
	var e: SimState.EnemyState = SimState.EnemyState.new()
	e.id = SimState.take_id(st)
	e.kind = &"grunt"
	e.x = st.player.x + dist
	e.y = st.player.y
	e.hp = 100.0
	e.max_hp = 100.0
	st.enemies.append(e)
	return e


func _charges() -> void:
	var flask: ToolDef = _tool(&"flask", ToolEffect.Kind.FREEZE, 3)
	var r: DataRegistry = _registry([flask])
	var st: SimState = _sim()
	Tools.fill_charges(st, r)
	_expect(Tools.charges_of(st, flask) == 3, "a run did not start with the tool's charges")
	_expect(st.tool_defs.has(&"flask"), "the run did not take the tool's record")
	# spend one, then start the next run: it is full again, and the empty count did not carry over
	_earn(st, 1000.0)
	_expect(Tools.buy(st, flask), "a charge could not be bought with the purse and income for it")
	_expect(Tools.charges_of(st, flask) == 2, "buying did not spend a charge")
	Tools.fill_charges(st, r)
	_expect(Tools.charges_of(st, flask) == 3, "the next run did not refill the charges")
	# a tool the run was not given reads zero, and cannot be bought
	_expect(Tools.charges_of(st, _tool(&"other", ToolEffect.Kind.HEAL)) == 0, "an ungiven tool had charges")
	# a run given a short list takes only those, which is how the bench reads one tool's band
	var a: ToolDef = _tool(&"a", ToolEffect.Kind.HEAL)
	var b: ToolDef = _tool(&"b", ToolEffect.Kind.HEAL)
	var two: DataRegistry = _registry([a, b])
	var one: SimState = _sim()
	Tools.fill_charges(one, two, [&"b"])
	_expect(Tools.charges_of(one, b) > 0, "a run given one tool did not take it")
	_expect(Tools.charges_of(one, a) == 0, "a run given one tool took another")
	# the real data: every tool is open at tier 0 today, because data/threats holds only tier 0
	# and the bible's tiers are recorded in ASSETS 9 to switch on when the tiers land. Each one is
	# also filled when the run names it, which is how a bench case prices a single tool.
	var real: SimState = _sim()
	Tools.fill_charges(real, reg)
	_expect(real.tool_charges.size() == reg.tools.size(), "a tier 0 run was not given the tools data opens")
	for id in reg.tools:
		var def: ToolDef = reg.tools[id] as ToolDef
		_expect(def.unlock_tier == -1, "a tool is gated behind a tier no run can play yet")
		_expect(Tools.charges_of(real, def) == def.charges, "a tool did not start with its own charges")


## Unlock tiers: a tool is in a run's row only from the tier it unlocks at, and -1 means always.
func _unlocks() -> void:
	var late: ToolDef = _tool(&"late", ToolEffect.Kind.HEAL)
	late.unlock_tier = 5
	var always: ToolDef = _tool(&"always", ToolEffect.Kind.HEAL)
	always.unlock_tier = -1
	var r: DataRegistry = _registry([late, always])
	# tier 0: the always tool is there, the tier 5 tool is not
	var low: SimState = _sim()
	_expect(Tools.run_tier(low) == 0, "a tier 0 run does not read as tier 0")
	Tools.fill_charges(low, r)
	_expect(Tools.charges_of(low, always) > 0, "an always-on tool was left out of a tier 0 run")
	_expect(Tools.charges_of(low, late) == 0, "a tier 5 tool was handed to a tier 0 run")
	_expect(not Tools.unlocked_for(low, late), "a tier 5 tool reads as unlocked at tier 0")
	# the same run at tier 5: both
	var high: SimState = _sim()
	var threat: ThreatDef = ThreatDef.new()
	threat.tier = 5
	high.threat_def = threat
	_expect(Tools.run_tier(high) == 5, "a tier 5 run does not read as tier 5")
	Tools.fill_charges(high, r)
	_expect(Tools.charges_of(high, late) > 0, "a tier 5 tool was left out of a tier 5 run")
	# a run with no ThreatDef reads tier 0 rather than crashing
	var bare: SimState = _sim()
	bare.threat_def = null
	_expect(Tools.run_tier(bare) == 0, "a run with no ThreatDef does not read as tier 0")


func _price() -> void:
	var st: SimState = _sim()
	var def: ToolDef = _tool(&"flask", ToolEffect.Kind.FREEZE, 3, 40.0, 6.0)
	_give(st, def)
	_near(Tools.price_of(st, def), 40.0, "the price at wave 0 is not the base")
	st.wave = 5
	_near(Tools.price_of(st, def), 70.0, "the price at wave 5 is not base + per_wave x 5")
	st.wave = 20
	_near(Tools.price_of(st, def), 160.0, "the price at wave 20 is not base + per_wave x 20")
	# the deck's own multiplier moves it, and only by what the mod says
	var plain: float = Tools.price_of(st, def)
	var modded: SimState = _sim()
	modded.wave = 20
	modded.mods.values[&"tool_cost"] = 0.5
	_near(Tools.price_of(modded, def), plain * 0.5, "the deck's tool_cost did not move the price")
	_expect(Tools.price_of(st, null) == 0.0, "a null tool had a price")


func _spend() -> void:
	var st: SimState = _sim()
	var def: ToolDef = _tool(&"flask", ToolEffect.Kind.HEAL, 2, 10.0, 5.0)
	_give(st, def)
	_earn(st, 1000.0)
	var purse: float = st.player.coins
	_expect(Tools.buy(st, def), "a charge could not be bought")
	_near(st.player.coins, purse - 10.0, "the buy did not take the price from the purse")
	_near(Tools.spent_on_tools(st), 10.0, "the buy was not recorded under tool")
	_expect(Tools.charges_of(st, def) == 1, "the buy did not spend a charge")
	_expect(Tools.buy(st, def), "the second charge could not be bought")
	_near(Tools.spent_on_tools(st), 20.0, "the second buy was not recorded under tool")
	_expect(not Tools.buy(st, def), "a third charge was bought with none left")
	_near(Tools.spent_on_tools(st), 20.0, "a refused buy still spent the coins")
	_expect(Tools.charges_of(st, def) == 0, "a refused buy still took a charge")


func _ceiling() -> void:
	var def: ToolDef = _tool(&"flask", ToolEffect.Kind.HEAL, 5, 10.0, 0.0)
	# no income: no ceiling, so no buy, however full the purse
	var none: SimState = _sim()
	_give(none, def)
	none.player.coins = 1000.0
	_expect(not Tools.can_buy(none, def), "a run with no income bought a tool")
	# income 100, ceiling 8, price 10: refused
	var thin: SimState = _sim()
	_give(thin, def)
	thin.stats.add_earned("ground", 100.0)
	thin.player.coins = 1000.0
	_expect(not Tools.can_buy(thin, def), "a buy past the 8% ceiling was allowed")
	# income 200, ceiling 16, price 10: allowed, and then only 6 of ceiling is left
	var wide: SimState = _sim()
	_give(wide, def)
	_earn(wide, 200.0)
	_expect(Tools.can_buy(wide, def), "a buy inside the ceiling was refused")
	_expect(Tools.buy(wide, def), "a buy inside the ceiling did not land")
	_expect(Tools.within_spend_share(bal, Tools.spent_on_tools(wide), Tools.income_of(wide)), "the run went past its ceiling")
	# and the ceiling is the balance's own number, not a literal here
	_near(Tools.spend_ceiling(bal, 1000.0), 1000.0 * bal.caps.tool_spend_share, "the ceiling is not the caps' share")
	_near(bal.caps.tool_spend_share, 0.08, "the tool spend share is not 8%")


func _effect() -> void:
	# the heal is the effect's own share of the castle, at the hero's level
	var st: SimState = _sim(1)
	var heal: ToolDef = _tool(&"heal", ToolEffect.Kind.HEAL, 2)
	_give(st, heal)
	_earn(st, 1000.0)
	st.base_max = 100.0
	st.base_hp = 50.0
	_expect(Tools.buy(st, heal), "the heal could not be bought")
	_near(st.base_hp, 70.0, "the level 1 heal is not 20% of the castle")
	# level 7 uses the level 7 magnitude, and the castle does not go past its maximum
	var st7: SimState = _sim(7)
	_give(st7, heal)
	_earn(st7, 1000.0)
	st7.base_max = 100.0
	st7.base_hp = 95.0
	_expect(Tools.buy(st7, heal), "the level 7 heal could not be bought")
	_near(st7.base_hp, 100.0, "the level 7 heal went past the castle's maximum")
	# the freeze holds what stands inside the radius and nothing outside it
	var fz: SimState = _sim(1)
	var freeze: ToolDef = _tool(&"freeze", ToolEffect.Kind.FREEZE, 2)
	freeze.effect.magnitude_l1 = 2.0
	freeze.effect.magnitude_l7 = 2.0
	_give(fz, freeze)
	_earn(fz, 1000.0)
	var near_e: SimState.EnemyState = _enemy(fz, 1.0)
	var far_e: SimState.EnemyState = _enemy(fz, 5.0)
	_expect(Tools.buy(fz, freeze), "the freeze could not be bought")
	_near(near_e.freeze_t, 2.0, "the freeze did not hold the enemy beside it")
	_near(far_e.freeze_t, 0.0, "the freeze reached an enemy outside its radius")
	# level 7 freezes for the level 7 duration
	var fz7: SimState = _sim(7)
	_give(fz7, freeze)
	_earn(fz7, 1000.0)
	var e7: SimState.EnemyState = _enemy(fz7, 1.0)
	_expect(Tools.buy(fz7, freeze), "the level 7 freeze could not be bought")
	_near(e7.freeze_t, 3.2, "the level 7 freeze is not its own duration")


func _timer() -> void:
	var st: SimState = _sim()
	var freeze: ToolDef = _tool(&"freeze", ToolEffect.Kind.FREEZE, 2)
	freeze.effect.magnitude_l1 = 2.0
	freeze.effect.magnitude_l7 = 2.0
	_give(st, freeze)
	_earn(st, 1000.0)
	_expect(st.tool_timers.is_empty(), "a run started with a tool timer running")
	_expect(Tools.buy(st, freeze), "the freeze could not be bought")
	_near(float(st.tool_timers.get(&"freeze", 0.0)), 2.0, "the tool's timer did not start at its duration")
	# it runs on the step's clock, and expires rather than sticking at zero
	for i in range(60):
		Tools.tick(st, DT)
	_near(float(st.tool_timers.get(&"freeze", 0.0)), 1.0, "the timer did not run on the step's clock")
	for i in range(90):
		Tools.tick(st, DT)
	_expect(not st.tool_timers.has(&"freeze"), "the timer never expired")


## The button row is data: one entry per tool, the price it costs now, the charges left, and
## whether a press would land. The view hook reads it and its press buys the charge.
func _row() -> void:
	var empty: SimState = _sim()
	_expect(Tools.row(empty).is_empty(), "a run with no tools had a button row")
	var st: SimState = _sim()
	var def: ToolDef = _tool(&"flask", ToolEffect.Kind.HEAL, 2, 10.0, 5.0)
	_give(st, def)
	var row: Array = Tools.row(st)
	_expect(row.size() == 1, "the button row does not have one entry per tool")
	var b: Dictionary = row[0]
	_expect(StringName(String(b["id"])) == &"flask", "the row's entry is not the tool")
	_near(float(b["price"]), 10.0, "the row's price is not the tool's price")
	_expect(int(b["charges"]) == 2, "the row's charges are not the tool's charges")
	_expect(not bool(b["enabled"]), "the row lit a button the run cannot buy")
	_earn(st, 1000.0)
	_expect(bool(Tools.row(st)[0]["enabled"]), "the row did not light a button the run can buy")
	var entries: Array = ToolRow.entries(st)
	_expect(entries.size() == 1, "the view hook dropped a tool")
	_expect(bool(entries[0]["enabled"]), "the view hook's entry is not enabled")
	var press: Callable = entries[0]["press"]
	_expect(press.call(), "the view hook's press did not buy the charge")
	_expect(Tools.charges_of(st, def) == 1, "the view hook's press did not spend a charge")
	_expect(int(ToolRow.entries(st)[0]["charges"]) == 1, "the view hook's charges did not follow the buy")


func _kinds() -> void:
	# the two kinds no tool names yet cannot be bought: the coins would buy nothing
	var st: SimState = _sim()
	var rally: ToolDef = _tool(&"rally", ToolEffect.Kind.RALLY, 2)
	_give(st, rally)
	_earn(st, 1000.0)
	_expect(not Tools.can_apply(rally), "a kind with no effect behind it is treated as landable")
	_expect(not Tools.can_buy(st, rally), "a kind with no effect behind it could be bought")
	_expect(not Tools.buy(st, rally), "a kind with no effect behind it was sold")
	_near(Tools.spent_on_tools(st), 0.0, "a kind with no effect behind it took the coins")
	for k in [ToolEffect.Kind.HEAL, ToolEffect.Kind.FREEZE, ToolEffect.Kind.BLAST,
			ToolEffect.Kind.BARRICADE, ToolEffect.Kind.CONSCRIPT, ToolEffect.Kind.TRUCE]:
		_expect(Tools.can_apply(_tool(&"t", k)), "a kind the five tools name is not landable")


## Powder Keg: the blast takes the effect's damage from what stands inside Balance's radius and
## leaves what stands outside it alone, through the one damage path, so a kill counts.
func _blast() -> void:
	var st: SimState = _sim()
	var keg: ToolDef = _tool(&"keg", ToolEffect.Kind.BLAST, 2, 10.0, 5.0)
	keg.effect.magnitude_l1 = 40.0
	keg.effect.magnitude_l7 = 90.0
	_give(st, keg)
	_earn(st, 1000.0)
	var near_e: SimState.EnemyState = _enemy(st, st.bal.tool_blast_radius - 0.2)
	var far_e: SimState.EnemyState = _enemy(st, st.bal.tool_blast_radius + 0.2)
	_expect(Tools.buy(st, keg), "the keg could not be bought")
	_near(near_e.hp, 60.0, "the blast did not take its damage from the enemy inside it")
	_near(far_e.hp, 100.0, "the blast reached an enemy outside its radius")
	# level 7 is the level 7 damage, and enough of it kills through the normal path
	var st7: SimState = _sim(7)
	_give(st7, keg)
	_earn(st7, 1000.0)
	var tough: SimState.EnemyState = _enemy(st7, 1.0)
	tough.hp = 80.0
	tough.max_hp = 80.0
	_expect(Tools.buy(st7, keg), "the level 7 keg could not be bought")
	_expect(tough.dead, "the level 7 blast did not kill an enemy it out-damaged")
	_expect(st7.stats.kills.get("tool", 0) > 0, "the blast's kill was not counted")


## Barricade: a solid goes onto the field, every body avoids it through the one collision path,
## and it lifts itself when its time is up.
func _barricade() -> void:
	var st: SimState = _sim()
	var wall: ToolDef = _tool(&"wall", ToolEffect.Kind.BARRICADE, 1, 10.0, 5.0)
	wall.effect.magnitude_l1 = 1.5
	wall.effect.duration_l1 = 4.0
	_give(st, wall)
	_earn(st, 1000.0)
	var solids_before: int = st.solids.size()
	_expect(Tools.buy(st, wall), "the barricade could not be bought")
	_expect(st.solids.size() == solids_before + 1, "the barricade is not on the field")
	_expect(st.tool_solids.size() == 1, "the barricade has no clock")
	_near(float(st.solids[solids_before].r), 1.5, "the barricade is not the effect's radius")
	# an enemy standing in it is pushed out, the way it is pushed out of scenery
	var e: SimState.EnemyState = _enemy(st, 0.1)
	var before: float = SimCollision.dist(e.x, e.y, st.player.x, st.player.y)
	SimCollision.avoid_solids(st.solids, e, e.r * st.bal.enemy_avoid_scale)
	_expect(SimCollision.dist(e.x, e.y, st.player.x, st.player.y) > before, "the barricade did not push an enemy out")
	# it stands for its duration and then lifts itself, and the field is clear again
	for i in range(260):
		Tools.tick(st, DT)
	_expect(st.tool_solids.is_empty(), "the barricade never lifted")
	_expect(st.solids.size() == solids_before, "the lifted barricade is still on the field")


## Conscription: peons raised on the spot, flagged as conscripted, and never past the cap.
func _conscript() -> void:
	var st: SimState = _sim()
	var press: ToolDef = _tool(&"press", ToolEffect.Kind.CONSCRIPT, 3, 10.0, 5.0)
	press.effect.magnitude_l1 = 3.0
	press.effect.magnitude_l7 = 4.0
	_give(st, press)
	_earn(st, 1000.0)
	_expect(Tools.buy(st, press), "the conscription could not be bought")
	var raised: int = 0
	for h in st.helpers:
		if h.conscripted:
			raised += 1
	_expect(raised == 3, "the conscription did not raise its three peons")
	# a second charge raises more, but the cap is the cap
	_expect(Tools.buy(st, press), "the second conscription could not be bought")
	_expect(Tools.buy(st, press), "the third conscription could not be bought")
	raised = 0
	for h in st.helpers:
		if h.conscripted:
			raised += 1
	_expect(raised == st.bal.conscript_max, "the conscription went past conscript_max")
	for h in st.helpers:
		if h.conscripted:
			_expect(h.kind == &"peon", "a conscripted helper is not a peon")
			break


## Truce: the gate holds shut and nobody swings at the castle while it runs.
func _truce() -> void:
	var st: SimState = _sim()
	var truce: ToolDef = _tool(&"truce", ToolEffect.Kind.TRUCE, 1, 10.0, 5.0)
	truce.effect.duration_l1 = 3.0
	truce.effect.duration_l7 = 4.5
	_give(st, truce)
	_earn(st, 1000.0)
	_expect(Tools.buy(st, truce), "the truce could not be bought")
	_near(st.truce_t, 3.0, "the truce clock did not start at its duration")
	# an enemy standing at the wall with a truce on: the castle takes nothing
	var e: SimState.EnemyState = _enemy(st, 0.2)
	e.x = st.bal.base_x
	e.y = st.bal.base_y + st.bal.castle_half + e.r + 0.05
	e.dmg = 10.0
	e.atk_rate = 0.5
	st.base_hp = st.base_max
	var hp: float = st.base_hp
	for i in range(90):
		Enemies.update_enemies(st, DT)
	_near(st.base_hp, hp, "an enemy swung at the castle during a truce")
	# and with the truce gone it swings again
	st.truce_t = 0.0
	for i in range(90):
		Enemies.update_enemies(st, DT)
	_expect(st.base_hp < hp, "the enemy never swung once the truce was over")
	# the gate: a wave with spawns left does not spawn while the truce runs
	var w: SimState = _sim()
	_give(w, truce)
	_earn(w, 1000.0)
	_expect(Tools.buy(w, truce), "the second truce could not be bought")
	w.wave = 1
	w.spawn_left = 5
	w.spawn_timer = 0.0
	w.wave_timer = w.bal.wave_interval
	var live: int = w.enemies.size()
	for i in range(120):
		Waves.update_waves(w, DT)
	_expect(w.enemies.size() == live, "a wave spawned during a truce")


func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		problems.append(what)


func _near(a: float, b: float, what: String, tol: float = 0.0001) -> void:
	_expect(absf(a - b) <= tol, "%s (got %f, want %f)" % [what, a, b])
