class_name Waves
extends RefCounted
## System 1 of 7: the wave clock and the spawner (ARCHITECTURE 7.1).
##
## Ported from the prototype's updateWaves and spawnEnemy. The order inside a step matters
## and is the prototype's: clear check, then the next wave, then the spawn timer.

const TAU := 6.283185307179586
## Wave-log/stat tag for a boss spawn; a spawn tag, not a content id.
const BOSS_TAG := &"boss"


## Spawns one enemy. By default it comes out of the forest at a random angle around the play
## area; `at` places it exactly (the boss uses the default ring like everyone else).
## Draw order is the prototype's: the kind roll, then the angle, then the speed jitter.
static func spawn_enemy(st: SimState, boss: bool, at = null, kind: StringName = &"") -> SimState.EnemyState:
	var k: StringName = BalanceMath.default_enemy_kind(st) if boss else (kind if kind != &"" else BalanceMath.pick_enemy_kind(st, st.rng, maxi(1, st.wave)))
	st.stats.add_spawn(BOSS_TAG if boss else k)
	# random site 3: the spawn angle
	var a: float = st.rng.next_float() * TAU
	var e: SimState.EnemyState = st.acquire_enemy()
	e.id = SimState.take_id(st)
	e.kind = k
	e.boss = boss
	e.x = at.x if at != null else st.bal.base_x + cos(a) * st.bal.world_spawn_radius
	e.y = at.y if at != null else st.bal.base_y + sin(a) * st.bal.world_spawn_radius
	# random site 4: the speed jitter, inside enemy_stats
	BalanceMath.enemy_stats_into(st, e, maxi(1, st.wave), boss, k)
	e.value = maxf(1.0, BalanceMath.js_round(e.value * st.mods.get_field(&"loot")))
	var def: EnemyDef = BalanceMath.enemy_def(st, k)
	e.fly = def.fly_height
	e.casts_heal = def.casts_heal
	e.cast = st.bal.shaman_first_cast
	e.atk = st.bal.enemy_atk_initial
	st.enemies.append(e)
	return e


static func update_waves(st: SimState, dt: float) -> void:
	st.wave_timer -= dt
	# a wave fully cleared: short pause, and the castle patches itself up a little
	if st.wave > 0 and st.spawn_left == 0 and st.enemies.is_empty() and st.wave_timer > st.bal.wave_break_time:
		st.wave_timer = st.bal.wave_break_time
		SimState.add_text(st, st.player.x, st.player.y, &"float.wave_cleared", {}, &"good")
		var heal: float = minf(
			BalanceMath.js_round(st.base_max * (BalanceMath.difficulty_row(st.bal, st.difficulty).clear_heal + st.mods.get_field(&"clear_heal"))),
			ceil(st.base_max - st.base_hp))
		if heal > 0.0:
			st.base_hp = minf(st.base_max, st.base_hp + heal)
			SimState.add_text(st, st.bal.base_x, st.bal.base_y, &"float.castle_heal", {"n": heal}, &"good")
		SimState.add_sfx(st, &"wave_clear")
	if st.wave_timer <= 0.0:
		if st.wave > 0:
			WaveLog.log(st)
		st.wave += 1
		st.spawn_left = int(BalanceMath.js_round(
			float(BalanceMath.wave_count(st.bal, st.wave, st.difficulty)) * count_mult(st)))
		st.spawn_timer = 0.0
		st.wave_timer = st.bal.wave_interval
		SimState.add_sfx(st, &"boss" if st.wave % st.bal.boss_every == 0 else &"wave")
		if st.wave % st.bal.boss_every == 0:
			spawn_enemy(st, true)
			SimState.add_text(st, st.player.x, st.player.y, &"float.boss_wave", {}, &"bad")
		else:
			SimState.add_text(st, st.player.x, st.player.y, &"float.wave", {"n": st.wave}, &"gold")
	if st.spawn_left > 0:
		st.spawn_timer -= dt
		if st.spawn_timer <= 0.0:
			spawn_enemy(st, false)
			st.spawn_left -= 1
			var per_wave: float = float(BalanceMath.wave_count(st.bal, st.wave, st.difficulty)) * count_mult(st)
			st.spawn_timer = maxf(st.bal.wave_spawn_min_gap, st.bal.wave_spawn_window / per_wave)


## A pad appears once enough builds exist. The unlock number is the pad's own data.
static func update_unlocks(st: SimState) -> void:
	for pad in st.pads:
		if not pad.active and not pad.done and pad.unlock <= st.built:
			pad.active = true
			if st.t > 0.0:
				SimState.add_text(st, pad.x, pad.y, &"float.new_pad", {}, &"cyan")


## The deck's enemy-count multiplier, under its cap (agents.md 1.5). The cap is data, and it
## is applied here because this is the one function that owns the wave count.
static func count_mult(st: SimState) -> float:
	var m: float = st.mods.get_field(&"enemy_count")
	if st.bal.caps == null:
		return m
	return minf(m, st.bal.caps.enemy_count_mult)
