extends SceneTree
## test_behaviours: the enemy `Behaviour` kinds do what their rows say (ARCHITECTURE 5.6).
##
## Each kind is tested on an `EnemyDef` built here and put in the run's own copy of the
## tables, so the behaviour is read from data and no shipped content is needed. A run with no
## behaviours reads zero everywhere and plays as it did (test_sim_timeline, test_determinism).

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	print("test_behaviours: the enemy behaviour kinds")
	_check_neutral()
	_check_leech()
	_check_slow_immune()
	_check_submerge()
	_check_tower_hunters()
	_check_hex()
	_check_raise_dead()
	_check_boss_mechanics()
	_check_reveal_and_repair()
	_check_aura_and_usurper()
	_check_v23()
	print("test_behaviours: %d checks, %d failures" % [checks, failures])
	print("test_behaviours: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("test_behaviours: FAIL %s" % message)


func near(a: float, b: float) -> bool:
	return absf(a - b) <= 0.0001


## A run with a def added for the kind under test: a copy of the warrior with the rows given.
func _run_with(id: StringName, rows: Array, tweak: Callable = Callable()) -> SimState:
	var st: SimState = Sim.create(2026, 0, [], null)
	var base := st.enemy_defs.get(BalanceMath.default_enemy_kind(st)) as EnemyDef
	var def := base.duplicate() as EnemyDef
	def.id = id
	def.roll_rank = 0
	def.behaviours = []
	for r in rows:
		def.behaviours.append(r)
	if tweak.is_valid():
		tweak.call(def)
	st.enemy_defs[id] = def
	st.enemies.clear()
	return st


func _row(kind: int, value: float = 0.0, interval: float = 0.0, duration: float = 0.0, radius: float = 0.0, cap: float = 0.0) -> Behaviour:
	var b := Behaviour.new()
	b.kind = kind
	b.value = value
	b.interval = interval
	b.duration = duration
	b.radius = radius
	b.cap = cap
	return b


## An enemy standing on the castle's edge with its attack ready.
func _at_castle(st: SimState, kind: StringName) -> SimState.EnemyState:
	var e: SimState.EnemyState = Waves.spawn_enemy(st, kind)
	e.x = st.bal.base_x
	e.y = st.bal.base_y
	e.atk = 0.0
	return e


func _check_neutral() -> void:
	var st: SimState = Sim.create(2026, 0, [], null)
	var e: SimState.EnemyState = Waves.spawn_enemy(st, BalanceMath.default_enemy_kind(st))
	_expect(e.leech == 0.0 and e.slow_floor == 0.0, "a plain enemy carries behaviour numbers")


## Leech: what it deals to the castle, it heals back by the share the row states.
func _check_leech() -> void:
	var st: SimState = _run_with(&"leechTest", [_row(Behaviour.Kind.LEECH, 0.5)])
	var e: SimState.EnemyState = _at_castle(st, &"leechTest")
	_expect(near(e.leech, 0.5), "the leech share is %s" % e.leech)
	e.hp = 1.0
	e.max_hp = 100.0
	var before: float = st.base_hp
	Enemies.update_enemies(st, 0.016)
	var taken: float = before - st.base_hp
	_expect(taken > 0.0, "the leech dealt nothing to the castle")
	_expect(near(e.hp, 1.0 + taken * 0.5), "the leech healed to %s, expected %s" % [e.hp, 1.0 + taken * 0.5])
	# it cannot heal past its maximum
	e.hp = e.max_hp - 0.01
	e.atk = 0.0
	Enemies.update_enemies(st, 0.016)
	_expect(e.hp <= e.max_hp, "the leech healed past its maximum")
	# a plain enemy heals nothing
	var plain: SimState = _run_with(&"plainTest", [])
	var p: SimState.EnemyState = _at_castle(plain, &"plainTest")
	p.hp = 1.0
	p.max_hp = 100.0
	Enemies.update_enemies(plain, 0.016)
	_expect(near(p.hp, 1.0), "a plain enemy healed")


## Golem: a slow cannot take its speed below the floor, a freeze still stops it.
func _check_slow_immune() -> void:
	var st: SimState = _run_with(&"golemTest", [_row(Behaviour.Kind.SLOW_IMMUNE, 0.6)])
	var plain: SimState = _run_with(&"plainTest", [])
	var moved: Array[float] = []
	for pair in [[st, &"golemTest"], [plain, &"plainTest"]]:
		var s: SimState = pair[0]
		var e: SimState.EnemyState = Waves.spawn_enemy(s, pair[1])
		e.x = s.bal.base_x + 10.0
		e.y = s.bal.base_y
		e.slow = 0.9
		e.slow_t = 5.0
		e.speed = 1.0
		var x0: float = e.x
		Enemies.update_enemies(s, 0.1)
		moved.append(x0 - e.x)
	_expect(near(moved[0], 0.06), "the golem moved %s under a 90%% slow, expected 0.06" % moved[0])
	_expect(near(moved[1], 0.01), "a plain enemy moved %s under a 90%% slow, expected 0.01" % moved[1])
	var f: SimState = _run_with(&"golemTest", [_row(Behaviour.Kind.SLOW_IMMUNE, 0.6)])
	var g: SimState.EnemyState = Waves.spawn_enemy(f, &"golemTest")
	g.x = f.bal.base_x + 10.0
	g.y = f.bal.base_y
	g.freeze_t = 5.0
	var gx: float = g.x
	Enemies.update_enemies(f, 0.1)
	_expect(near(g.x, gx), "a frozen golem moved")


## Burrower: surfaced for the rest of the period, under for `duration` of every `interval`,
## walking the whole time and hitting only when it is up.
func _check_submerge() -> void:
	var st: SimState = _run_with(&"burrowTest", [_row(Behaviour.Kind.SUBMERGE, 0.0, 12.0, 3.0)])
	var e: SimState.EnemyState = Waves.spawn_enemy(st, &"burrowTest")
	e.x = st.bal.base_x + 30.0
	e.y = st.bal.base_y
	_expect(not e.submerged, "a burrower spawns under the ground")
	var under: float = 0.0
	var x0: float = e.x
	var steps: int = 1200
	var dt: float = 0.01
	for i in range(steps):
		Enemies.update_enemies(st, dt)
		if e.submerged:
			under += dt
	_expect(absf(under - 3.0) < 0.05, "the burrower spent %s s under in 12 s, expected 3" % under)
	_expect(e.x < x0, "the burrower did not walk")
	# at the castle while under: no hit; once up: a hit
	var s2: SimState = _run_with(&"burrowTest", [_row(Behaviour.Kind.SUBMERGE, 0.0, 12.0, 3.0)])
	var c: SimState.EnemyState = _at_castle(s2, &"burrowTest")
	c.submerged = true
	c.sub_t = 1.0
	var hp0: float = s2.base_hp
	Enemies.update_enemies(s2, 0.016)
	_expect(s2.base_hp == hp0, "a submerged burrower hit the castle")
	c.submerged = false
	c.sub_t = 5.0
	c.atk = 0.0
	Enemies.update_enemies(s2, 0.016)
	_expect(s2.base_hp < hp0, "a surfaced burrower did not hit the castle")


## A tower standing in a fresh run: the first build plot, paid for and completed.
func _with_tower(st: SimState) -> SimState.BuildingState:
	for pad in st.pads:
		if pad.kind == &"build":
			pad.tower_type = st.tower_defs.keys()[0]
			PlayerSim.complete_pad(st, pad)
			break
	return st.buildings[0] if not st.buildings.is_empty() else null


## Sapper and Harpy: they go for the nearest building, not the castle, and hit it until it
## falls. The upgrade plot goes with it, nothing is refunded, and once no tower stands they
## turn on the castle.
func _check_tower_hunters() -> void:
	for pair in [[EnemyDef.Target.TOWER, [], false], [EnemyDef.Target.CASTLE, [_row(Behaviour.Kind.DIVE_TOWER)], true]]:
		var tweak := func(def: EnemyDef) -> void:
			def.target = pair[0]
			def.flying = pair[2]
		var st: SimState = _run_with(&"hunterTest", pair[1], tweak)
		var b: SimState.BuildingState = _with_tower(st)
		_expect(b != null and near(b.hp, st.bal.tower_hp), "a new tower has %s health" % (b.hp if b != null else -1.0))
		if b == null:
			continue
		var upgrade_pads: int = 0
		for p in st.pads:
			if p.building_id == b.id:
				upgrade_pads += 1
		_expect(upgrade_pads == 1, "the tower has %d upgrade plots before the hit" % upgrade_pads)
		var coins: float = st.player.coins
		var e: SimState.EnemyState = Waves.spawn_enemy(st, &"hunterTest")
		e.hp = 1000000.0
		e.max_hp = 1000000.0
		e.x = b.x - 6.0
		e.y = b.y
		var castle0: float = st.base_hp
		for i in range(2400):
			Enemies.update_enemies(st, 0.05)
			if st.buildings.is_empty():
				break
		_expect(st.buildings.is_empty(), "the hunter did not bring the tower down")
		_expect(st.base_hp == castle0, "the hunter hit the castle while a tower stood")
		for p in st.pads:
			_expect(p.building_id != b.id, "the upgrade plot outlived its tower")
		_expect(st.player.coins == coins, "destroying a tower refunded coins")
		# with no tower left it turns on the castle
		e.atk = 0.0
		e.x = st.bal.base_x
		e.y = st.bal.base_y
		Enemies.update_enemies(st, 0.05)
		_expect(st.base_hp < castle0, "with no tower left the hunter did not turn on the castle")
	# a plain enemy ignores towers
	var plain: SimState = _run_with(&"plainTest", [])
	var pb: SimState.BuildingState = _with_tower(plain)
	var pe: SimState.EnemyState = Waves.spawn_enemy(plain, &"plainTest")
	pe.x = pb.x + 0.2
	pe.y = pb.y
	pe.atk = 0.0
	Enemies.update_enemies(plain, 0.05)
	_expect(near(pb.hp, plain.bal.tower_hp), "a plain enemy hit a tower")


## Hexer: every `interval` it switches off the nearest tower for `duration`, and a switched-off
## tower does not fire.
func _check_hex() -> void:
	var st: SimState = _run_with(&"hexTest", [_row(Behaviour.Kind.DISABLE_TOWER, 1.0, 10.0, 3.0)])
	var b: SimState.BuildingState = _with_tower(st)
	var e: SimState.EnemyState = Waves.spawn_enemy(st, &"hexTest")
	e.hp = 1000000.0
	e.max_hp = 1000000.0
	e.speed = 0.0
	e.x = b.x - 5.0
	e.y = b.y
	for i in range(99):
		Enemies.update_enemies(st, 0.1)
	_expect(b.disabled_t == 0.0, "the hex fired before its interval")
	Enemies.update_enemies(st, 0.1)
	Enemies.update_enemies(st, 0.1)
	_expect(near(b.disabled_t, 3.0), "the tower is off for %s s, expected 3" % b.disabled_t)
	# off means it does not shoot: an enemy in range and a ready tower, and no shot
	var prey: SimState.EnemyState = Waves.spawn_enemy(st, &"hexTest")
	prey.x = b.x + 1.0
	prey.y = b.y
	prey.speed = 0.0
	prey.dis_every = 0.0
	b.cd = 0.0
	var shots: int = st.shots.size()
	Towers.update_buildings(st, 0.1)
	_expect(st.shots.size() == shots, "a hexed tower fired")
	for i in range(31):
		Towers.update_buildings(st, 0.1)
	_expect(b.disabled_t == 0.0, "the hex did not wear off")
	# a hex cast with no tower in reach waits for one
	var s2: SimState = _run_with(&"hexTest", [_row(Behaviour.Kind.DISABLE_TOWER, 1.0, 1.0, 3.0)])
	var h: SimState.EnemyState = Waves.spawn_enemy(s2, &"hexTest")
	h.speed = 0.0
	for i in range(30):
		Enemies.update_enemies(s2, 0.1)
	var late: SimState.BuildingState = _with_tower(s2)
	Enemies.update_enemies(s2, 0.1)
	_expect(late.disabled_t > 0.0, "a waiting hex did not land on the tower that appeared")


## Necromancer: raises the newest body within reach as half health, once per interval, up to
## its cap, and a raised body leaves no corpse of its own.
func _check_raise_dead() -> void:
	var st: SimState = _run_with(&"necroTest", [_row(Behaviour.Kind.RAISE_DEAD, 0.5, 6.0, 0.0, 3.0, 2.0)])
	st.wave = 7
	var necro: SimState.EnemyState = Waves.spawn_enemy(st, &"necroTest")
	necro.hp = 1000000.0
	necro.max_hp = 1000000.0
	necro.speed = 0.0
	necro.x = st.bal.base_x + 20.0
	necro.y = st.bal.base_y
	# three bodies: two in reach, one far away
	var kinds: Array = []
	for off in [1.0, 2.0, 9.0]:
		var v: SimState.EnemyState = Waves.spawn_enemy(st, &"necroTest")
		v.x = necro.x + off
		v.y = necro.y
		v.speed = 0.0
		v.rs_every = 0.0
		Enemies.kill_enemy(st, v, null, "archer")
		kinds.append(v.kind)
	_expect(st.corpse_head == 3, "the field remembers %d deaths, expected 3" % st.corpse_head)
	var count0: int = st.enemies.size()
	for i in range(59):
		Enemies.update_enemies(st, 0.1)
	var living: int = 0
	for e in st.enemies:
		if not e.dead and e.raised:
			living += 1
	_expect(living == 0, "a body was raised before the interval")
	Enemies.update_enemies(st, 0.1)
	Enemies.update_enemies(st, 0.1)
	var raised: Array = []
	for e in st.enemies:
		if e.raised:
			raised.append(e)
	_expect(raised.size() == 1, "%d bodies raised at the first interval, expected 1" % raised.size())
	if raised.size() == 1:
		var r: SimState.EnemyState = raised[0]
		_expect(absf(r.x - (necro.x + 2.0)) < 0.5, "the newest body in reach was not the one raised (x %s)" % r.x)
		_expect(r.undead, "a raised body is not undead")
		var full: SimState.EnemyState = Waves.spawn_enemy(st, &"necroTest")
		_expect(r.hp <= full.hp * 0.5 + 1.0, "the raised stands up with %s health of %s" % [r.hp, full.hp])
		full.dead = true
	# the cap: two raises in all, the far body is out of reach
	for i in range(300):
		necro.x = st.bal.base_x + 20.0
		necro.y = st.bal.base_y
		Enemies.update_enemies(st, 0.1)
	var total: int = 0
	for e in st.enemies:
		if e.raised:
			total += 1
	_expect(necro.rs_n == 2, "the necromancer raised %d, expected 2: two bodies in reach, then nothing in reach" % necro.rs_n)
	_expect(total == 2, "%d raised bodies on the field, expected 2" % total)
	_expect(st.corpse_head == 3, "a raised body left a corpse")


# --- the boss mechanics ---------------------------------------------------------------------

## A run whose final boss carries the mechanic given, and the boss spawned.
func _boss(kind: int, value: float = 0.0, interval: float = 0.0, duration: float = 0.0, radius: float = 0.0, phases: Array = []) -> Array:
	var st: SimState = _run_with(&"hunterTest", [], func(def: EnemyDef) -> void:
		def.target = EnemyDef.Target.TOWER)
	var m := Mechanic.new()
	m.kind = kind
	m.value = value
	m.interval = interval
	m.duration = duration
	m.radius = radius
	for ph in phases:
		m.phases.append(ph)
	var bd := BossDef.new()
	bd.mechanic = m
	st.boss_def = bd
	st.wave = 20
	var boss: SimState.EnemyState = Waves.spawn_boss(st, true)
	boss.hp = 1000.0
	boss.max_hp = 1000.0
	return [st, boss]


func _check_boss_mechanics() -> void:
	# armour
	var r: Array = _boss(Mechanic.Kind.ARMOUR, 4.0)
	_expect(r[1].armour == 4.0, "the armour mechanic gave the boss %s armour" % r[1].armour)
	# shield_while: half damage while an armoured non-boss lives, full once it is gone
	r = _boss(Mechanic.Kind.SHIELD_WHILE, 0.5)
	var st: SimState = r[0]
	var boss: SimState.EnemyState = r[1]
	var bearer: SimState.EnemyState = Waves.spawn_enemy(st, &"hunterTest")
	bearer.armour = 2.0
	var hp0: float = boss.hp
	Enemies.damage_enemy(st, boss, 10.0, null, "cannon")
	_expect(near(hp0 - boss.hp, 5.0), "a shielded boss took %s of a 10 hit" % (hp0 - boss.hp))
	bearer.dead = true
	hp0 = boss.hp
	Enemies.damage_enemy(st, boss, 10.0, null, "cannon")
	_expect(near(hp0 - boss.hp, 10.0), "an unshielded boss took %s of a 10 hit" % (hp0 - boss.hp))
	# raise: the boss raises the newest body in reach
	r = _boss(Mechanic.Kind.RAISE, 0.5, 6.0, 0.0, 3.0)
	st = r[0]
	boss = r[1]
	boss.speed = 0.0
	boss.x = st.bal.base_x + 20.0
	boss.y = st.bal.base_y
	var body: SimState.EnemyState = Waves.spawn_enemy(st, &"hunterTest")
	body.x = boss.x + 1.0
	body.y = boss.y
	body.armour = 0.0
	Enemies.kill_enemy(st, body, null, "archer")
	for i in range(62):
		boss.x = st.bal.base_x + 20.0
		boss.y = st.bal.base_y
		Enemies.update_enemies(st, 0.1)
	var raised: int = 0
	for e in st.enemies:
		if e.raised:
			raised += 1
	_expect(raised == 1, "the raising boss raised %d" % raised)
	# submerge
	r = _boss(Mechanic.Kind.SUBMERGE, 0.0, 15.0, 4.0)
	_expect(r[1].sub_every == 15.0 and r[1].sub_for == 4.0, "the submerge mechanic did not reach the boss")
	# disable_towers: three at once
	r = _boss(Mechanic.Kind.DISABLE_TOWERS, 3.0, 12.0, 3.0)
	st = r[0]
	boss = r[1]
	boss.speed = 0.0
	boss.x = st.bal.base_x - 30.0
	boss.y = st.bal.base_y
	var built: int = 0
	for pad in st.pads:
		if pad.kind == &"build" and built < 3:
			pad.tower_type = st.tower_defs.keys()[0]
			PlayerSim.complete_pad(st, pad)
			built += 1
	for i in range(121):
		boss.x = st.bal.base_x - 30.0
		boss.y = st.bal.base_y
		Enemies.update_enemies(st, 0.1)
	var off: int = 0
	for b in st.buildings:
		if b.disabled_t > 0.0:
			off += 1
	_expect(off == built and built == 3, "%d of %d towers are off" % [off, built])
	# drain: a hit on the castle heals the boss
	r = _boss(Mechanic.Kind.DRAIN, 1.0)
	st = r[0]
	boss = r[1]
	boss.speed = 0.0
	boss.x = st.bal.base_x - 30.0
	boss.hp = 500.0
	var grunt: SimState.EnemyState = _at_castle(st, &"hunterTest")
	grunt.hunts_tower = false
	var b0: float = st.base_hp
	Enemies.update_enemies(st, 0.016)
	var taken: float = b0 - st.base_hp
	_expect(taken > 0.0 and near(boss.hp, minf(boss.max_hp, 500.0 + taken)), "the drain healed the boss to %s after %s" % [boss.hp, taken])
	# sapper pairs: a sapper spawn brings the extras, and they do not bring more
	r = _boss(Mechanic.Kind.SAPPER_PAIRS, 1.0)
	st = r[0]
	st.enemies.clear()
	Waves.spawn_enemy(st, &"hunterTest")
	_expect(st.enemies.size() == 2, "a sapper spawn made %d bodies, expected a pair" % st.enemies.size())
	_expect(r[1].strongest and r[1].hunts_tower, "the Siege Master does not hunt the strongest tower")
	# dive: landing on a tower brings the harpies
	r = _boss(Mechanic.Kind.DIVE, 2.0)
	_expect(r[1].dive_spawn == 2 and r[1].hunts_tower, "the dive mechanic did not reach the boss")
	st = r[0]
	boss = r[1]
	var harpy := (st.enemy_defs.get(&"hunterTest") as EnemyDef).duplicate() as EnemyDef
	harpy.id = &"harpyTest"
	harpy.behaviours = [_row(Behaviour.Kind.DIVE_TOWER)]
	st.enemy_defs[&"harpyTest"] = harpy
	var tw: SimState.BuildingState = _with_tower(st)
	boss.hp = 1000000.0
	boss.max_hp = 1000000.0
	boss.x = tw.x - 0.3
	boss.y = tw.y
	var before: int = st.enemies.size()
	Enemies.update_enemies(st, 0.016)
	var harpies: int = 0
	for e in st.enemies:
		if e.kind == &"harpyTest":
			harpies += 1
	_expect(harpies == 2, "a landing brought %d harpies, expected 2 (bodies %d to %d)" % [harpies, before, st.enemies.size()])
	# phases: speed and damage follow health
	var p1 := Phase.new()
	p1.at = 0.6
	p1.speed_mult = 1.5
	p1.damage_mult = 2.0
	var p2 := Phase.new()
	p2.at = 0.3
	p2.speed_mult = 2.0
	p2.damage_mult = 3.0
	r = _boss(Mechanic.Kind.PHASES, 0.0, 0.0, 0.0, 0.0, [p1, p2])
	st = r[0]
	boss = r[1]
	boss.speed = 0.0
	var base_dmg: float = boss.base_dmg
	boss.hp = 700.0
	Enemies.update_enemies(st, 0.016)
	_expect(boss.phase == -1, "a boss at 70%% is in phase %d" % boss.phase)
	boss.hp = 500.0
	Enemies.update_enemies(st, 0.016)
	_expect(boss.phase == 0 and near(boss.dmg, base_dmg * 2.0), "a boss at 50%% is in phase %d with damage %s" % [boss.phase, boss.dmg])
	boss.hp = 100.0
	Enemies.update_enemies(st, 0.016)
	_expect(boss.phase == 1 and near(boss.dmg, base_dmg * 3.0), "a boss at 10%% is in phase %d" % boss.phase)


## The Watchtower sees a burrower under the ground and shoots it; another tower does not.
## The Tinker's pulse mends the hurt tower nearest to it.
func _check_reveal_and_repair() -> void:
	var st: SimState = _run_with(&"burrowTest", [_row(Behaviour.Kind.SUBMERGE, 0.0, 12.0, 3.0)])
	var b: SimState.BuildingState = _with_tower(st)
	var e: SimState.EnemyState = Waves.spawn_enemy(st, &"burrowTest")
	e.x = b.x + 1.0
	e.y = b.y
	e.speed = 0.0
	e.submerged = true
	e.sub_every = 0.0
	BalanceMath.tower_stats_into(st, b, st.tower_mult)
	for reveals in [false, true]:
		b.s_reveal = reveals
		b.stats_dirty = false
		b.cd = 0.0
		var shots: int = st.shots.size()
		Towers.update_buildings(st, 0.016)
		_expect((st.shots.size() > shots) == reveals, "a tower with reveal %s fired at a burrower: %s" % [reveals, st.shots.size() > shots])
	var t: SimState = Sim.create(2026, 0, [], null, &"normal", &"threat", null, {}, &"tinker", 1)
	var tb: SimState.BuildingState = _with_tower(t)
	_expect(tb != null, "no tower for the repair check")
	if tb == null:
		return
	t.base_max = 100.0
	t.base_hp = 100.0
	tb.hp = 10.0
	t.hero_timer = 0.0
	for i in range(500):
		Towers.update_buildings(t, 1.0 / 60.0)
		if tb.hp > 10.0:
			break
	_expect(tb.hp > 10.0 and tb.hp <= t.bal.tower_hp, "the Tinker's pulse left the hurt tower at %s" % tb.hp)


## The aura gives enemies near the boss a speed and a damage bonus. The Usurper's phases turn a
## shield on at 100%, a raise at 60% and an aura at 30%.
func _check_aura_and_usurper() -> void:
	var r: Array = _boss(Mechanic.Kind.AURA, 0.25, 0.0, 0.0, 3.0)
	var st: SimState = r[0]
	var m: Mechanic = st.boss_def.mechanic
	m.value2 = 0.15
	var boss: SimState.EnemyState = r[1]
	boss.aura_sp_b = 0.25
	boss.aura_dm_b = 0.15
	boss.speed = 0.0
	boss.x = st.bal.base_x - 20.0
	boss.y = st.bal.base_y
	var near_e: SimState.EnemyState = Waves.spawn_enemy(st, &"hunterTest")
	near_e.hunts_tower = false
	near_e.x = boss.x + 1.0
	near_e.y = boss.y
	var far_e: SimState.EnemyState = Waves.spawn_enemy(st, &"hunterTest")
	far_e.hunts_tower = false
	far_e.x = boss.x + 10.0
	far_e.y = boss.y
	Enemies.update_enemies(st, 0.016)
	_expect(near(near_e.aura_sp, 1.25) and near(near_e.aura_dm, 1.15), "an enemy in the aura has %s speed and %s damage" % [near_e.aura_sp, near_e.aura_dm])
	_expect(near_e.aura_sp > 1.0 and far_e.aura_sp == 1.0 and far_e.aura_dm == 1.0, "an enemy outside the aura got a bonus")
	# the damage lands at the castle
	var hit: Array = []
	for pair in [[near_e, 1.15], [far_e, 1.0]]:
		var s2: SimState = _run_with(&"hunterTest", [])
		var g: SimState.EnemyState = _at_castle(s2, &"hunterTest")
		g.hunts_tower = false
		g.aura_dm = pair[1]
		var b0: float = s2.base_hp
		Enemies.update_enemies(s2, 0.016)
		hit.append(b0 - s2.base_hp)
	_expect(hit[1] > 0.0 and near(hit[0], hit[1] * 1.15), "the castle took %s from an aura-boosted hit and %s from a plain one" % [hit[0], hit[1]])
	# the Usurper
	var shield := Mechanic.new()
	shield.kind = Mechanic.Kind.SHIELD_WHILE
	shield.value = 0.5
	var raise := Mechanic.new()
	raise.kind = Mechanic.Kind.RAISE
	raise.value = 0.5
	raise.interval = 6.0
	raise.radius = 3.0
	var aura := Mechanic.new()
	aura.kind = Mechanic.Kind.AURA
	aura.value = 0.25
	aura.value2 = 0.15
	aura.radius = 3.0
	var phases: Array = []
	for row in [[1.0, shield], [0.6, raise], [0.3, aura]]:
		var ph := Phase.new()
		ph.at = row[0]
		ph.mechanics.append(row[1])
		phases.append(ph)
	var u: Array = _boss(Mechanic.Kind.PHASES, 0.0, 0.0, 0.0, 0.0, phases)
	var us: SimState = u[0]
	var usurper: SimState.EnemyState = u[1]
	usurper.speed = 0.0
	usurper.x = us.bal.base_x - 20.0
	usurper.y = us.bal.base_y
	Enemies.update_enemies(us, 0.016)
	_expect(usurper.shield == 0.5 and usurper.rs_every == 0.0 and usurper.aura_r == 0.0, "the Usurper at full health has the wrong mechanics")
	usurper.hp = 500.0
	Enemies.update_enemies(us, 0.016)
	_expect(usurper.rs_every == 6.0 and usurper.aura_r == 0.0, "the Usurper at 50%% has the wrong mechanics (raise %s, aura %s)" % [usurper.rs_every, usurper.aura_r])
	usurper.hp = 200.0
	Enemies.update_enemies(us, 0.016)
	_expect(usurper.aura_r == 3.0 and us.aura_on, "the Usurper at 20%% has no aura")
	# a diving boss flies when the dive kind does
	var fl: Array = _boss(Mechanic.Kind.DIVE, 2.0)
	# the real data has a diving kind now (the Harpy), so the boss flies as high as that kind does
	var dive_kind: StringName = Behaviours.kind_with(fl[0], Behaviour.Kind.DIVE_TOWER)
	var dive_fly: float = BalanceMath.enemy_def(fl[0], dive_kind).fly_height if dive_kind != &"" else 0.0
	_expect(near(fl[1].fly, dive_fly), "a diving boss flies at %s, expected %s" % [fl[1].fly, dive_fly])
	var s3: SimState = _run_with(&"harpyTest", [_row(Behaviour.Kind.DIVE_TOWER)], func(def: EnemyDef) -> void:
		def.flying = true
		def.fly_height = 1.5)
	var bd := BossDef.new()
	bd.mechanic = Mechanic.new()
	bd.mechanic.kind = Mechanic.Kind.DIVE
	bd.mechanic.value = 2.0
	s3.boss_def = bd
	s3.wave = 20
	var queen: SimState.EnemyState = Waves.spawn_boss(s3, true)
	_expect(near(queen.fly, 1.5), "the Queen flies at %s, expected 1.5" % queen.fly)


## V23 refuses a boss mechanic its consumer cannot use, and passes the good ones.
func _check_v23() -> void:
	var good := Mechanic.new()
	good.kind = Mechanic.Kind.SHIELD_WHILE
	good.value = 0.5
	var late := Phase.new()
	late.at = 0.3
	var early := Phase.new()
	early.at = 0.6
	var nested := Mechanic.new()
	nested.kind = Mechanic.Kind.PHASES
	var in_phase := Phase.new()
	in_phase.at = 0.5
	in_phase.mechanics.append(nested)
	var cases: Array = [
		["a good shield", good, 0],
		["a shield above 1", _mech(Mechanic.Kind.SHIELD_WHILE, 1.5), 1],
		["a raise with no interval", _mech(Mechanic.Kind.RAISE, 0.5), 1],
		["an aura with no reach", _mech(Mechanic.Kind.AURA, 0.25), 1],
		["a submerge longer than its period", _mech(Mechanic.Kind.SUBMERGE, 0.0, 3.0, 4.0), 1],
		["phases that rise", _phased([late, early]), 1],
		["phases inside a phase", _phased([in_phase]), 1],
		["phases that descend", _phased([early, late]), 0],
	]
	for c in cases:
		var reg := DataRegistry.scan("res://data")
		for entry in reg.entries.get("bosses", []):
			var boss := entry["def"] as BossDef
			boss.mechanic = c[1]
		var found: int = 0
		for problem in DataValidator.validate(reg)["problems"]:
			if String(problem).contains("V23"):
				found += 1
		_expect((found > 0) == (int(c[2]) > 0), "V23 on %s reported %d problems, expected %s" % [c[0], found, "some" if int(c[2]) > 0 else "none"])


func _mech(kind: int, value: float = 0.0, interval: float = 0.0, duration: float = 0.0) -> Mechanic:
	var m := Mechanic.new()
	m.kind = kind
	m.value = value
	m.interval = interval
	m.duration = duration
	return m


func _phased(list: Array) -> Mechanic:
	var m := Mechanic.new()
	m.kind = Mechanic.Kind.PHASES
	for p in list:
		m.phases.append(p)
	return m
