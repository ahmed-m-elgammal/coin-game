extends SceneTree
## agents.md 2.2, Balance.enemy_knockback: a hit that does not kill shoves a walking enemy back
## away from the castle over the flash time; 0.0 does nothing, a kill and a boss are not shoved.
##
## Usage:  godot --headless --script tests/test_knockback.gd
## Exit:   0 every check holds, 1 one failed.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	print("test_knockback: non-lethal hit shove")
	var bal: Balance = Sim.balance().duplicate()
	bal.enemy_knockback = 0.3
	_off_by_default()
	_shoved(bal)
	_not_shoved_when_killed_or_boss(bal)
	print("test_knockback: %d checks, %d failures" % [checks, failures])
	print("test_knockback: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _make(bal: Balance) -> SimState:
	var st: SimState = Sim.create(7, 0, [], bal)
	st.enemies.clear()
	return st


func _distance(st: SimState, e: SimState.EnemyState) -> float:
	return Vector2(e.x - st.bal.base_x, e.y - st.bal.base_y).length()


func _off_by_default() -> void:
	_check(is_equal_approx(Sim.balance().enemy_knockback, 0.3), "the shipped knockback is the 0.3 the bench measured")
	_check(Balance.new().enemy_knockback == 0.0, "a Balance with no data row has no knockback")


func _shoved(bal: Balance) -> void:
	var st := _make(bal)
	var e := Waves.spawn_enemy(st, &"warrior")
	e.hp = 1000.0
	e.max_hp = 1000.0
	st.enemies.append(e)
	var d0 := _distance(st, e)
	Enemies.damage_enemy(st, e, 1.0, null, "archer")
	_check(e.kick > 0.0, "a surviving hit queues a shove")
	# frozen, so the only thing that moves it is the shove
	e.freeze_t = 10.0
	var steps := int(ceil(bal.enemy_hit_flash / (1.0 / 60.0))) + 1
	for i in steps:
		Enemies.update_enemies(st, 1.0 / 60.0)
	_check(e.kick == 0.0, "the shove is delivered within the flash time")
	_check(absf((_distance(st, e) - d0) - bal.enemy_knockback) < 0.001, "it lands exactly enemy_knockback tiles further from the castle (%.4f)" % (_distance(st, e) - d0))


func _not_shoved_when_killed_or_boss(bal: Balance) -> void:
	var st := _make(bal)
	var e := Waves.spawn_enemy(st, &"warrior")
	e.hp = 0.5
	st.enemies.append(e)
	Enemies.damage_enemy(st, e, 1000.0, null, "archer")
	_check(e.kick == 0.0, "a killing blow does not queue a shove")
	var b := Waves.spawn_enemy(st, &"warrior")
	b.boss = true
	b.hp = 1000.0
	st.enemies.append(b)
	Enemies.damage_enemy(st, b, 1.0, null, "archer")
	_check(b.kick == 0.0, "a boss is not shoved")
	var off: Balance = Sim.balance().duplicate()
	off.enemy_knockback = 0.0
	var none := _make(off)
	var n := Waves.spawn_enemy(none, &"warrior")
	n.hp = 1000.0
	none.enemies.append(n)
	Enemies.damage_enemy(none, n, 1.0, null, "archer")
	_check(n.kick == 0.0, "with enemy_knockback 0 a hit shoves nothing")


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("  FAIL %s" % what)
