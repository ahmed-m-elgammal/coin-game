class_name Enemies
extends RefCounted
## System 3 of 7: damage, death, the mage's heal and the walk to the castle
## (ARCHITECTURE 7.1). Ported from the prototype's updateEnemies, killEnemy, damageEnemy,
## cardDamage and shamanCast.

const TAU := 6.283185307179586


## Kills one enemy: the tower that did it gets the coins on its table, anything else drops
## them on the ground in a small scatter (random site 5 in ARCHITECTURE 7.3).
##
## The boss on the run's last wave is the win condition (ARCHITECTURE 5.10): killing it ends
## the run where it stands, with the wave it died on as the last row of the wave log.
static func kill_enemy(st: SimState, e: SimState.EnemyState, by_tower, source: String) -> void:
	e.dead = true
	st.stats.add_kill(source)
	if e.boss:
		st.stats.bosses += 1
	st.events.append({"type": &"enemy_died", "x": e.x, "y": e.y, "boss": e.boss, "kind": e.kind})
	if e.final and not st.over:
		st.stats.final_boss = true
		st.over = true
		st.outcome = &"win"
		WaveLog.log(st)
		SimState.add_sfx(st, &"run_win")
	if by_tower != null:
		by_tower.table += e.value
		st.events.append({"type": &"coin_fly", "from_x": e.x, "from_y": e.y, "to_tower": by_tower.id})
	else:
		var n: int = int(minf(e.value, float(st.bal.drop_scatter_max)))
		var remaining: float = e.value
		for i in range(n):
			var worth: float = remaining if i == n - 1 else floor(e.value / float(n))
			remaining -= worth
			var a: float = st.rng.next_range(0.0, TAU)
			var speed: float = st.rng.next_range(st.bal.drop_scatter_speed_min, st.bal.drop_scatter_speed_max)
			var c: SimState.DropState = st.acquire_drop()
			c.id = SimState.take_id(st)
			c.x = e.x
			c.y = e.y
			c.z = st.bal.drop_spawn_z
			c.vx = cos(a) * speed
			c.vy = sin(a) * speed
			c.vz = st.rng.next_range(st.bal.drop_lift_min, st.bal.drop_lift_max)
			c.worth = worth
			st.drops.append(c)


## The deck's multipliers on one hit, by who hits and who is hit. Every field is a lookup in
## the effect registry, so a new card is data (ARCHITECTURE 5.4).
static func card_damage(st: SimState, e: SimState.EnemyState, dmg: float, source: String) -> float:
	var m: CardMods = st.mods
	var k: float = m.get_field(&"all_dmg")
	if source == "archer":
		k *= m.get_field(&"archer_dmg")
	if source == "sword":
		k *= m.get_field(&"sword_dmg")
	if source == "dog":
		var wolf: float = m.get_field(&"wolf_dmg")
		k *= wolf
		if wolf > 1.0:
			k *= 1.0 + st.bal.wolf_wave_step * float(st.wave)
		if e.boss:
			k *= m.get_field(&"wolf_boss_mult")
	if source == "cannon" and e.boss:
		k *= m.get_field(&"cannon_boss")
	if e.fly != 0.0:
		k *= m.get_field(&"flyer_dmg")
	if e.boss:
		k *= m.get_field(&"boss_dmg")
	return dmg * k


static func damage_enemy(st: SimState, e: SimState.EnemyState, dmg: float, tower, source: String) -> void:
	if e.dead:
		return
	e.hp -= card_damage(st, e, dmg, source)
	e.hit = st.bal.enemy_hit_flash
	if e.hp <= 0.0:
		kill_enemy(st, e, tower, source)


## The mage: every few seconds it heals the enemies near it, itself included.
static func shaman_cast(st: SimState, e: SimState.EnemyState, dt: float) -> void:
	e.cast -= dt
	if e.cast > 0.0:
		return
	e.cast = st.bal.shaman_every
	var any: bool = false
	for o in st.enemies:
		if o.dead or o.hp >= o.max_hp or SimCollision.dist(o.x, o.y, e.x, e.y) > st.bal.shaman_range:
			continue
		o.hp = minf(o.max_hp, o.hp + ceil(o.max_hp * st.bal.shaman_pct * st.mods.get_field(&"heal_mult")))
		o.healed = st.bal.enemy_heal_flash
		any = true
	if any:
		e.healed = st.bal.enemy_heal_flash
		e.lunge = st.bal.enemy_lunge_cast
		SimState.add_sfx(st, &"heal", e.x, e.y)


static func update_enemies(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	for e in st.enemies:
		if e.dead:
			continue
		e.hit = maxf(0.0, e.hit - dt)
		e.lunge = maxf(0.0, e.lunge - dt)
		e.healed = maxf(0.0, e.healed - dt)
		if e.casts_heal:
			shaman_cast(st, e, dt)
		var dx: float = bal.base_x - e.x
		var dy: float = bal.base_y - e.y
		var d: float = SimCollision.hypot(dx, dy)
		var box: float = maxf(absf(dx), absf(dy))
		if box < bal.castle_half + e.r + bal.enemy_castle_pad:
			e.attacking = true
			# whoever attacks the castle burns under the oil card, a fraction of a warrior's
			# health per second
			var oil: float = st.mods.get_field(&"wall_burn")
			if oil > 0.0:
				e.hp -= oil * BalanceMath.wave_hp(bal, maxi(1, st.wave), st.difficulty, st.m_t) * dt
				if e.hp <= 0.0:
					kill_enemy(st, e, null, "castle")
					continue
			e.atk -= dt
			if e.atk <= 0.0:
				e.atk = e.atk_rate
				e.lunge = bal.enemy_lunge_attack
				st.base_hp -= e.dmg
				st.stats.base_damage += e.dmg
				st.events.append({"type": &"base_hit"})
				SimState.add_text(st, e.x, e.y, &"float.damage", {"n": e.dmg}, &"bad")
				if st.base_hp <= 0.0:
					st.base_hp = 0.0
					st.over = true
					st.outcome = &"loss"
					WaveLog.log(st)
					SimState.add_sfx(st, &"game_over")
			continue
		e.attacking = false
		# the moat card slows whatever comes close to the castle
		var sp: float = e.speed
		if box < bal.castle_half + bal.enemy_moat_radius_add:
			# castle_slow is an amount of slow, not a factor (ARCHITECTURE 5.4)
			sp *= maxf(0.0, 1.0 - st.mods.get_field(&"castle_slow"))
		e.x += dx / d * sp * dt
		e.y += dy / d * sp * dt
		# trees and rocks: they go around them, each on its own side so they do not pile up;
		# flyers pass over
		if e.fly == 0.0:
			SimCollision.avoid_solids(st.solids, e, e.r * bal.enemy_avoid_scale, dx / d, dy / d, sp * dt, 1 if e.id % 2 else -1)
	# simple separation
	var es: Array = st.enemies
	for i in range(es.size()):
		for j in range(i + 1, es.size()):
			var a = es[i]
			var b = es[j]
			if (a.fly == 0.0) != (b.fly == 0.0):
				continue
			var dx: float = b.x - a.x
			var dy: float = b.y - a.y
			var d: float = SimCollision.hypot(dx, dy)
			var min_d: float = a.r + b.r
			if d > 0.0 and d < min_d:
				var push: float = (min_d - d) / 2.0
				a.x -= dx / d * push
				a.y -= dy / d * push
				b.x += dx / d * push
				b.y += dy / d * push
	# and nobody gets pushed inside the castle or an obstacle
	for e in es:
		if e.fly == 0.0:
			SimCollision.avoid_solids(st.solids, e, e.r * bal.enemy_avoid_scale)
		var ex: float = e.x - bal.base_x
		var ey: float = e.y - bal.base_y
		var lim: float = bal.castle_half + e.r
		if absf(ex) < lim and absf(ey) < lim:
			if absf(ex) > absf(ey):
				e.x = bal.base_x + (signf(ex) if ex != 0.0 else 1.0) * lim
			else:
				e.y = bal.base_y + (signf(ey) if ey != 0.0 else 1.0) * lim
	# dead enemies leave the array here, in place: the order of the survivors is part of the
	# simulation, so nothing may be swapped or reallocated, and a dead record goes back on the
	# free list for the next spawn
	var write: int = 0
	for read in range(st.enemies.size()):
		var e = st.enemies[read]
		if e.dead:
			st.release_enemy(e)
		else:
			if write != read:
				st.enemies[write] = e
			write += 1
	st.enemies.resize(write)
