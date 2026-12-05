class_name Waves
extends RefCounted
## System 1 of 7: the wave clock, the spawner and the shape of the run (ARCHITECTURE 7.1).
##
## Ported from the prototype's updateWaves and spawnEnemy. The order inside a step matters
## and is the prototype's: clear check, then the next wave, then the spawn timer.
##
## E4 put a run around the clock (ARCHITECTURE 5.10): the last wave comes from the RunDef, a
## mini boss stands on the waves it names, the tier's boss on the boss wave, and a card offer
## follows six of the waves. A run ends on the boss or on the castle; it never just runs out
## of waves.

const TAU := 6.283185307179586
## Wave-log/stat tag for a boss spawn; a spawn tag, not a content id.
const BOSS_TAG := &"boss"


## Spawns one ordinary enemy at a random angle around the play area. Draw order is the
## prototype's: the kind roll, then the angle, then the speed jitter.
static func spawn_enemy(st: SimState, kind: StringName = &"") -> SimState.EnemyState:
	var k: StringName = kind if kind != &"" else BalanceMath.pick_enemy_kind(st, st.rng, maxi(1, st.wave))
	st.stats.add_spawn(k)
	# random site 3: the spawn angle
	var a: float = st.rng.next_float() * TAU
	var e: SimState.EnemyState = st.acquire_enemy()
	e.id = SimState.take_id(st)
	e.kind = k
	e.boss = false
	e.final = false
	e.x = st.bal.base_x + cos(a) * st.bal.world_spawn_radius
	e.y = st.bal.base_y + sin(a) * st.bal.world_spawn_radius
	# random site 4: the speed jitter, inside enemy_stats
	BalanceMath.enemy_stats_into(st, e, maxi(1, st.wave), false, k, false)
	_dress(st, e, k)
	# Siege Master: a sapper arrives with `pair_extra` more of its kind. The extras are spawned
	# with the count held at zero, so they do not bring pairs of their own.
	if st.pair_extra > 0 and BalanceMath.enemy_def(st, k).target == EnemyDef.Target.TOWER:
		var extra: int = st.pair_extra
		st.pair_extra = 0
		for i in range(extra):
			spawn_enemy(st, k)
		st.pair_extra = extra
	return e


## A body raised from the dead (raise_dead): the kind that died, where it fell, standing up with
## `hp_share` of its health. It reads as undead (Grave Salt), is marked raised so it leaves no
## corpse of its own, and is worth what a spawn of its kind is worth.
static func spawn_raised(st: SimState, kind: StringName, x: float, y: float, hp_share: float) -> SimState.EnemyState:
	st.stats.add_spawn(kind)
	var e: SimState.EnemyState = st.acquire_enemy()
	e.id = SimState.take_id(st)
	e.kind = kind
	e.boss = false
	e.final = false
	e.x = x
	e.y = y
	BalanceMath.enemy_stats_into(st, e, maxi(1, st.wave), false, kind, false)
	e.hp = maxf(1.0, BalanceMath.js_round(e.hp * hp_share))
	e.max_hp = e.hp
	_dress(st, e, kind)
	e.undead = true
	e.raised = true
	return e


## Spawns the tier's boss, as a mini boss (waves 5, 10, 15: x3 health, no mechanic) or as
## the final boss (the boss wave: the tier boss, which is the run's win condition).
##
## A boss draws the spawn angle and nothing else: its speed is the flat `boss_speed_mult`, so
## there is no jitter draw, which is the prototype's order for a boss spawn.
static func spawn_boss(st: SimState, final_boss: bool) -> SimState.EnemyState:
	var k: StringName = BalanceMath.default_enemy_kind(st)
	st.stats.add_spawn(BOSS_TAG)
	var a: float = st.rng.next_float() * TAU
	var e: SimState.EnemyState = st.acquire_enemy()
	e.id = SimState.take_id(st)
	e.kind = k
	e.boss = true
	e.final = final_boss
	e.x = st.bal.base_x + cos(a) * st.bal.world_spawn_radius
	e.y = st.bal.base_y + sin(a) * st.bal.world_spawn_radius
	BalanceMath.enemy_stats_into(st, e, maxi(1, st.wave), true, k, final_boss)
	_dress(st, e, k)
	if final_boss:
		Behaviours.dress_boss(st, e)
	return e


## The tier's elite escort (Modifier.ELITE, the Elite Escorts tier): one extra body of the kind
## the tier names, at `elite_hp` times its own health, on each of the waves the modifier names.
## It arrives through the ordinary spawn path, so it draws the same two numbers an ordinary
## spawn draws (sites 3 and 4 of ARCHITECTURE 7.3) and a run stays a pure function of its seed.
## A tier that names no kind fields the kind it introduces, and then the wave's own roll.
static func spawn_elite(st: SimState) -> void:
	var kind: StringName = st.threat.elite_target
	if kind == &"" and st.threat_def != null:
		kind = st.threat_def.new_enemy
	var e: SimState.EnemyState = spawn_enemy(st, kind)
	if e == null:
		return
	e.hp = maxf(1.0, BalanceMath.js_round(e.hp * st.threat.elite_hp))
	e.max_hp = e.hp
	e.elite = true


## The part of a spawn that is the same for a boss and for an ordinary enemy: the loot card's
## multiplier and the behaviour the record reads from its data row.
static func _dress(st: SimState, e: SimState.EnemyState, k: StringName) -> void:
	# the loot multiplier comes from CardMods already under its cap (T8.1)
	e.value = maxf(1.0, BalanceMath.js_round(e.value * st.mods.loot()))
	var def: EnemyDef = BalanceMath.enemy_def(st, k)
	e.fly = def.fly_height
	e.casts_heal = def.casts_heal
	e.cast = st.bal.shaman_first_cast
	e.atk = st.bal.enemy_atk_initial
	# what the card fields need to read on this record, copied once at spawn
	e.armour = float(def.armour)
	e.undead = def.undead
	Behaviours.dress(e, def)
	st.enemies.append(e)


static func update_waves(st: SimState, dt: float) -> void:
	st.wave_timer -= dt
	# a wave fully cleared: short pause, and the castle patches itself up a little
	if st.wave > 0 and st.spawn_left == 0 and st.enemies.is_empty() and st.wave_timer > st.bal.wave_break_time:
		st.wave_timer = st.bal.wave_break_time
		SimState.add_text(st, st.player.x, st.player.y, &"float.wave_cleared", {}, &"good")
		var heal: float = minf(
			BalanceMath.js_round(st.base_max * (BalanceMath.difficulty_row(st.bal, st.difficulty).clear_heal + st.mods.get_field(&"clear_heal")) * st.threat.clear_heal),
			ceil(st.base_max - st.base_hp))
		if heal > 0.0:
			st.base_hp = minf(st.base_max, st.base_hp + heal)
			SimState.add_text(st, st.bal.base_x, st.bal.base_y, &"float.castle_heal", {"n": heal}, &"good")
		# the economy cards pay here, once per cleared wave (T8.1)
		wave_end_bonus(st)
		SimState.add_sfx(st, &"wave_clear")
	if st.wave_timer <= 0.0:
		# the offer that follows this wave opens before the wave is logged and before the
		# next one starts, so the player picks with the wave behind them; the run resumes
		# from here, which is why the log is guarded by wave_logged
		if Cards.due(st, st.wave):
			Cards.open(st)
			if st.offer_active:
				return
		if st.wave > 0 and st.wave_logged != st.wave:
			WaveLog.log(st)
			st.wave_logged = st.wave
		# the run ends on the boss or on the castle. A run that outlives its last wave
		# without either has no next wave to start, so the clock idles instead of
		# inventing one.
		if st.wave >= st.waves_total:
			st.wave_timer = st.bal.wave_interval
			return
		st.wave += 1
		st.spawn_left = int(BalanceMath.js_round(
			float(BalanceMath.wave_count(st.bal, st.wave, st.difficulty)) * count_mult(st)))
		st.spawn_timer = 0.0
		st.wave_timer = st.bal.wave_interval
		var mini: bool = st.mini_boss_waves.has(st.wave)
		var final_wave: bool = st.wave == st.boss_wave
		SimState.add_sfx(st, &"boss" if (mini or final_wave) else &"wave")
		if final_wave:
			spawn_boss(st, true)
			SimState.add_text(st, st.player.x, st.player.y, &"float.boss_wave", {}, &"bad")
		elif mini:
			spawn_boss(st, false)
			SimState.add_text(st, st.player.x, st.player.y, &"float.boss_wave", {}, &"bad")
		else:
			SimState.add_text(st, st.player.x, st.player.y, &"float.wave", {"n": st.wave}, &"gold")
		if st.threat.elite_waves.has(st.wave):
			spawn_elite(st)
	# a truce holds the gate shut: the wave is not cancelled, it waits
	if st.spawn_left > 0 and st.truce_t <= 0.0:
		st.spawn_timer -= dt
		if st.spawn_timer <= 0.0:
			spawn_enemy(st)
			st.spawn_left -= 1
			var per_wave: float = float(BalanceMath.wave_count(st.bal, st.wave, st.difficulty)) * count_mult(st)
			st.spawn_timer = maxf(st.bal.wave_spawn_min_gap, st.bal.wave_spawn_window / per_wave)


## The economy cards that pay at the end of a wave (T8.1): a flat purse, interest on the coins
## the run is carrying under its cap, and the share of every tower's table the cart collects.
## The only reader of `wave_gold`, `interest`, `interest_cap` and `table_share`.
static func wave_end_bonus(st: SimState) -> void:
	var m: CardMods = st.mods
	var bal: Balance = st.bal
	var paid: float = m.get_field(&"wave_gold")
	var share: float = m.get_field(&"table_share")
	if share > 0.0:
		for b in st.buildings:
			if b.table <= 0.0:
				continue
			var take: float = b.table * share
			b.table -= take
			paid += take
	var rate: float = m.get_field(&"interest")
	if rate > 0.0:
		var ceiling: float = bal.interest_cap_base + m.get_field(&"interest_cap")
		paid += minf(st.player.coins * rate, ceiling)
	if paid <= 0.0:
		return
	st.player.coins += paid
	st.stats.add_earned("bonus", paid)


## A pad appears once enough builds exist. The unlock number is the pad's own data.
static func update_unlocks(st: SimState) -> void:
	for pad in st.pads:
		if not pad.active and not pad.done and pad.unlock <= st.built:
			pad.active = true
			if st.t > 0.0:
				SimState.add_text(st, pad.x, pad.y, &"float.new_pad", {}, &"cyan")


## The multiplier on a wave's size: the deck's own, already under its cap (agents.md 1.5), and
## then the tier's (Modifier.COUNT, the Swarm tier). The cap holds the deck's pile; a tier is
## content, so it multiplies on top of the capped number instead of inside it.
static func count_mult(st: SimState) -> float:
	# CardMods holds the multiplier already under its cap (T8.1); the wave count is still this
	# function's to apply, because this is the one place a wave's size is worked out
	return st.mods.enemy_count() * st.threat.count
