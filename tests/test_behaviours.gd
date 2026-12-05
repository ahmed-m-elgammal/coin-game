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
