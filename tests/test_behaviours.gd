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
