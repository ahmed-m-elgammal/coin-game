class_name Enemies
extends RefCounted
## System 3 of 7: damage, death, the mage's heal and the walk to the castle
## (ARCHITECTURE 7.1). Ported from the prototype's updateEnemies, killEnemy, damageEnemy,
## cardDamage and shamanCast.
##
## T8.1 made this file the single home of the card fields that land on an enemy: the damage
## multipliers (`card_damage`), the flat armour and the three fields that cut it, the on-hit
## riders (`apply_hit`), and the castle's own defences (`update_enemies`). Each field is read
## in exactly one of them, which is what `sim/data/effect_fields.gd` records.

const TAU := 6.283185307179586


## Kills one enemy: the tower that did it gets the coins on its table, anything else drops
## them on the ground in a small scatter (random site 5 in ARCHITECTURE 7.3).
##
## The boss on the run's last wave is the win condition (ARCHITECTURE 5.10): killing it ends
## the run where it stands, with the wave it died on as the last row of the wave log.
static func kill_enemy(st: SimState, e: SimState.EnemyState, by_tower, source: String) -> void:
	e.dead = true
	st.stats.add_kill(source)
	st.hero_kills += 1
	HeroPerks.skeleton_kill(st)
	# Assay: a coin for every kill, on top of what the enemy was worth (T8.1)
	var bounty: float = st.mods.get_field(&"per_kill_gold")
	if bounty > 0.0:
		st.player.coins += bounty
		st.stats.add_earned("bonus", bounty)
	if e.boss:
		st.stats.bosses += 1
	st.events.append({"type": &"enemy_died", "x": e.x, "y": e.y, "boss": e.boss, "kind": e.kind})
	Behaviours.leave_corpse(st, e)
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
##
## `damage_mod` and `boss_mod` are the two fields the attacker's own row names (a tower's
## `TowerDef.damage_mod`, the hero's sword, the wolf), which is how a new weapon picks up the
## cards that scale it without a branch here on who fired. `boss_mod` only lands on a boss.
static func card_damage(st: SimState, e: SimState.EnemyState, dmg: float, source: String,
		damage_mod: StringName = &"", boss_mod: StringName = &"", tower = null) -> float:
	var m: CardMods = st.mods
	var bal: Balance = st.bal
	var k: float = m.get_field(&"all_dmg")
	if damage_mod != &"":
		var line: float = m.get_field(damage_mod)
		# the pack card is the one whose bonus grows with the wave (bible 3.7)
		if source == "dog" and line > 1.0:
			line *= 1.0 + bal.wolf_wave_step * float(st.wave)
		k *= line
	if e.boss and boss_mod != &"":
		k *= m.get_field(boss_mod)
	if e.fly != 0.0:
		k *= m.get_field(&"flyer_dmg")
	if e.boss:
		k *= m.get_field(&"boss_dmg")
	if e.undead:
		k *= m.get_field(&"undead_dmg")
	# the Falconer's falcon marks what it is on, and everything hits a marked enemy harder
	if e.mark > 1.0:
		k *= e.mark
	# Hunter's Mark: a finishing bonus on a target already below the line
	if e.max_hp > 0.0 and e.hp <= e.max_hp * bal.execute_below:
		k *= m.get_field(&"execute_dmg")
	# Berserk: the hero hits harder while the castle is losing
	if (source == "sword" or source == "bow") and st.base_hp <= st.base_max * bal.berserk_below:
		k *= 1.0 + m.get_field(&"berserk")
	# Coin Blade: the hero's damage, charged by the coins picked up inside its window
	if source == "sword" or source == "bow":
		k *= 1.0 + m.coin_dmg_bonus(st.coin_charge)
	# Last Stand: a tower's damage, scaled by how much of the castle is gone
	if tower != null:
		var missing: float = 0.0
		if st.base_max > 0.0:
			missing = clampf(1.0 - st.base_hp / st.base_max, 0.0, 1.0)
		k *= 1.0 + m.last_stand_bonus(missing)
	# a card that marks the target rather than the hit (Tremor Sense)
	k *= e.vuln
	return dmg * k


## One hit landing on one enemy: the flat armour first, then the riders a card leaves behind.
## Returns the damage that gets through, which is what the enemy loses.
##
## This is the only place armour is read. `armour_pierce` (Bodkin Points, archer hits only),
## `armour_reduce` (Wardrum, every hit) and `armour_strip` (Shatter Shell, on the target for a
## few seconds) are the three fields that cut it, and they are read here and nowhere else.
static func apply_hit(st: SimState, e: SimState.EnemyState, dmg: float, source: String) -> float:
	var m: CardMods = st.mods
	var bal: Balance = st.bal
	var cut: float = m.get_field(&"armour_reduce")
	if source == "archer":
		cut += m.get_field(&"armour_pierce")
	if e.strip_t > 0.0:
		cut += e.strip
	var through: float = dmg
	if e.armour > 0.0:
		through = maxf(0.0, dmg - maxf(0.0, e.armour - cut))
	# Suppressing Fire: an archer hit slows what it lands on
	if source == "archer":
		var slow: float = m.get_field(&"archer_slow")
		if slow > 0.0:
			e.slow = slow
			e.slow_t = bal.slow_duration
	# Mortar Emplacement and Shatter Shell: what a cannon hit leaves behind
	if source == "cannon":
		var burn: float = m.get_field(&"cannon_burn")
		if burn > 0.0:
			e.burn_dps = through * burn
			e.burn_t = bal.burn_duration
		var strip: float = m.get_field(&"armour_strip")
		if strip > 0.0:
			e.strip = strip
			e.strip_t = bal.armour_strip_duration
	# Shield Captain: half damage while a shieldbearer lives
	if e.shield > 0.0 and Behaviours.shield_up(st):
		through *= e.shield
	return through


## The one damage path. Returns the damage that landed on this enemy, after the cards and the
## armour have had their say, so a caller that needs to count what it did (the Powder Keg, T10.2)
## reads it here instead of working it out from a health difference.
static func damage_enemy(st: SimState, e: SimState.EnemyState, dmg: float, tower, source: String,
		damage_mod: StringName = &"", boss_mod: StringName = &"") -> float:
	if e.dead:
		return 0.0
	var amount: float = card_damage(st, e, dmg, source, damage_mod, boss_mod, tower)
	if amount <= 0.0:
		return 0.0
	amount = apply_hit(st, e, amount, source)
	# what this hit landed, and that it landed: the two numbers a card that multiplies all damage
	# is read on, per hit rather than per wave (T8.3)
	st.stats.enemy_damage += amount
	st.stats.hits += 1
	# a hit that leaves the enemy standing carries the deck's multiplier and nothing else, which
	# is what a card that multiplies all damage is read on (T8.3)
	if e.hp > amount:
		st.stats.nonlethal_damage += amount
		st.stats.nonlethal_hits += 1
	if e.hp >= e.max_hp:
		st.stats.first_hit_damage += amount
		st.stats.first_hit_count += 1
	if e.boss:
		st.stats.add_boss_damage(source, amount)
	e.hp -= amount
	e.hit = st.bal.enemy_hit_flash
	if e.hp <= 0.0:
		kill_enemy(st, e, tower, source)
	elif not e.boss:
		# the shove the flash comes with; update_enemies delivers it (Balance.enemy_knockback)
		e.kick = st.bal.enemy_knockback
	return amount


## The mage: every few seconds it heals the enemies near it, itself included. The share of
## maximum health it heals is the balance's, unless the tier states its own (Modifier.MAGE,
## the Veteran Mages tier), which is the one place that number is read.
static func shaman_cast(st: SimState, e: SimState.EnemyState, dt: float) -> void:
	e.cast -= dt
	if e.cast > 0.0:
		return
	e.cast = st.bal.shaman_every
	var pct: float = st.bal.shaman_pct
	if st.threat.mage_heal > 0.0:
		pct = st.threat.mage_heal
	var any: bool = false
	for o in st.enemies:
		if o.dead or o.hp >= o.max_hp or SimCollision.dist(o.x, o.y, e.x, e.y) > st.bal.shaman_range:
			continue
		o.hp = minf(o.max_hp, o.hp + ceil(o.max_hp * pct * st.mods.get_field(&"heal_mult")))
		o.healed = st.bal.enemy_heal_flash
		any = true
	if any:
		e.healed = st.bal.enemy_heal_flash
		e.lunge = st.bal.enemy_lunge_cast
		SimState.add_sfx(st, &"heal", e.x, e.y)


## Arrow Slits: the castle shoots the closest enemy inside its reach, on its own clock. Called
## once per step from update_enemies, so the interval is a step count and not a per-enemy one.
static func castle_turret(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	var turret: float = st.mods.get_field(&"castle_turret")
	if turret <= 0.0:
		return
	st.turret_t -= dt
	if st.turret_t > 0.0:
		return
	var victim = null
	var best: float = bal.castle_turret_radius
	for e in st.enemies:
		if e.dead or e.submerged:
			continue
		var d: float = SimCollision.dist(e.x, e.y, bal.base_x, bal.base_y)
		if d < best:
			best = d
			victim = e
	if victim == null:
		return
	st.turret_t = bal.castle_turret_interval
	damage_enemy(st, victim, turret, null, "castle")


## The enemy side of the Necromancer's mechanic (T9.3). A raised skeleton is a body that fights,
## so the enemy side has to be able to hit it: the nearest helper with health on its record inside
## the enemy's own reach is the one it swings at, on the enemy's attack clock and for the enemy's
## own damage, and the enemy stands still while it does. Only a helper with health is a target, so
## a dog or a peon is still walked past, and the falcon is in the air and untouched.
##
## Returns true when the enemy spent its step swinging, so the caller does not also walk it.
## The scan is O(helpers) per enemy, the same order as the helper pass and bounded by the
## skeleton cap (docs/PERF.md).
static func swing_at_helper(st: SimState, e: SimState.EnemyState, dt: float) -> bool:
	var bal: Balance = st.bal
	var reach: float = e.r + bal.helper_radius_peon + bal.enemy_helper_pad
	var target: SimState.HelperState = null
	var best: float = reach
	for h in st.helpers:
		if h.hp <= 0.0:
			continue
		var d: float = SimCollision.dist(e.x, e.y, h.x, h.y)
		if d < best:
			best = d
			target = h
	if target == null:
		return false
	e.atk -= dt
	if e.atk > 0.0:
		return true
	e.atk = e.atk_rate
	e.lunge = bal.enemy_lunge_attack
	target.hp -= e.dmg
	if target.hp <= 0.0:
		Helpers.kill_helper(st, target)
	return true


## Scratch for the separation pass, kept here so a step allocates nothing.
static var _sep_x := PackedFloat64Array()
static var _sep_y := PackedFloat64Array()
static var _sep_r := PackedFloat64Array()
static var _sep_fly := PackedByteArray()


static func update_enemies(st: SimState, dt: float) -> void:
	# the Falconer's marks run out on the same step the enemies move
	HeroPerks.marks_tick(st, dt)
	var bal: Balance = st.bal
	var m: CardMods = st.mods
	castle_turret(st, dt)
	if st.aura_on:
		Behaviours.aura_tick(st)
	for e in st.enemies:
		if e.dead:
			continue
		e.hit = maxf(0.0, e.hit - dt)
		if e.final:
			Behaviours.phase_tick(st, e)
		if e.kick > 0.0:
			# delivered evenly over the flash, away from the castle, then it walks on
			var shove: float = minf(e.kick, bal.enemy_knockback * dt / maxf(0.001, bal.enemy_hit_flash))
			var kd: float = SimCollision.hypot(bal.base_x - e.x, bal.base_y - e.y)
			if kd > 0.0:
				e.x -= (bal.base_x - e.x) / kd * shove
				e.y -= (bal.base_y - e.y) / kd * shove
			e.kick -= shove
		e.lunge = maxf(0.0, e.lunge - dt)
		e.healed = maxf(0.0, e.healed - dt)
		# the card timers a hit left on this enemy (T8.1)
		e.slow_t = maxf(0.0, e.slow_t - dt)
		e.strip_t = maxf(0.0, e.strip_t - dt)
		if e.burn_t > 0.0:
			e.burn_t = maxf(0.0, e.burn_t - dt)
			e.hp -= e.burn_dps * dt
			if e.hp <= 0.0:
				kill_enemy(st, e, null, "cannon")
				continue
		# Tremor Sense: a burrowed enemy is found, and takes more while it is out
		if e.submerged and st.mods.has_field(&"burrow_reveal"):
			e.submerged = false
			e.sub_every = 0.0
			e.vuln = 1.0 + m.get_field(&"burrow_reveal")
		Behaviours.burrow_tick(e, dt)
		if not e.submerged:
			Behaviours.hex_tick(st, e, dt)
			Behaviours.raise_tick(st, e, dt)
		if e.casts_heal and not e.submerged:
			shaman_cast(st, e, dt)
		# A sapper or a diving harpy goes for the nearest building while one stands, and for
		# the castle after that
		var prey: SimState.BuildingState = Behaviours.nearest_tower(st, e.x, e.y, e.strongest) if e.hunts_tower else null
		var dx: float = (prey.x if prey != null else bal.base_x) - e.x
		var dy: float = (prey.y if prey != null else bal.base_y) - e.y
		var d: float = SimCollision.hypot(dx, dy)
		var box: float = maxf(absf(dx), absf(dy))
		if prey != null and d < bal.tower_contact + e.r:
			if e.submerged:
				continue
			if not e.attacking and e.dive_spawn > 0:
				Behaviours.dive_spawn(st, e)
			e.attacking = true
			e.atk -= dt
			if e.atk <= 0.0:
				e.atk = e.atk_rate
				e.lunge = bal.enemy_lunge_attack
				Behaviours.hit_tower(st, prey, e.dmg * e.aura_dm)
			continue
		if prey == null and box < bal.castle_half + e.r + bal.enemy_castle_pad:
			# a burrower at the wall waits under the ground; it hits only once it is up
			if e.submerged:
				continue
			# a truce: they reach the wall and stand at it, and nothing is swung
			e.attacking = st.truce_t <= 0.0
			if not e.attacking:
				# the swing the castle did not take, counted on the enemy's own clock: it stands
				# at the gate for as long as the truce runs and every interval it would have
				# swung in is one hit the castle never took (T10.2). The clock is separate from
				# `atk`, so the truce does not move when the next real swing lands.
				e.held += dt
				if e.held >= e.atk_rate:
					e.held -= e.atk_rate
					st.stats.swings_stopped += 1
				continue
			e.held = 0.0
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
				# Barbican: the castle takes less from every hit
				var taken: float = e.dmg * maxf(0.0, 1.0 - m.get_field(&"castle_armor")) * st.threat.castle_damage * e.aura_dm
				st.base_hp -= taken
				st.stats.base_damage += taken
				# Leech Mother: the boss heals from everything that hits the castle
				if st.drain_on:
					Behaviours.drain_castle(st, taken)
				# Leech: it heals back a share of what it just took from the castle
				if e.leech > 0.0:
					e.hp = minf(e.max_hp, e.hp + taken * e.leech)
					e.healed = bal.enemy_heal_flash
					SimState.add_sfx(st, &"leech_drain", e.x, e.y)
				st.events.append({"type": &"base_hit"})
				SimState.add_text(st, e.x, e.y, &"float.damage", {"n": taken}, &"bad")
				# Spikes: whoever hits the wall takes damage for it
				var thorns: float = m.get_field(&"thorns")
				if thorns > 0.0:
					e.hp -= thorns
					if e.hp <= 0.0:
						kill_enemy(st, e, null, "castle")
						continue
				# Second Wind: once a run, a castle about to fall patches itself up
				if not st.second_wind_used and st.base_hp > 0.0 and st.base_hp <= st.base_max * bal.second_wind_below:
					if st.mods.flags.get(&"second_wind", false):
						st.second_wind_used = true
						st.base_hp = minf(st.base_max, st.base_hp + st.base_max * m.get_field(&"second_wind"))
						SimState.add_text(st, bal.base_x, bal.base_y, &"float.castle_heal", {"n": st.base_hp}, &"good")
						SimState.add_sfx(st, &"wave_clear")
				if st.base_hp <= 0.0:
					st.base_hp = 0.0
					st.over = true
					st.outcome = &"loss"
					WaveLog.log(st)
					SimState.add_sfx(st, &"game_over")
			continue
		e.attacking = false
		# A helper that fights is a body an enemy swings at (T9.3): it stands and hits on the
		# same clock it hits the castle with, and only walks on when the body falls.
		if not e.submerged and swing_at_helper(st, e, dt):
			continue
		# the moat card slows whatever comes close to the castle, and an archer hit slows what
		# it lands on for a moment (Suppressing Fire)
		var sp: float = e.speed
		# a frozen enemy does not move at all until the potion's ice runs out
		if e.freeze_t > 0.0:
			e.freeze_t = maxf(0.0, e.freeze_t - dt)
			sp = 0.0
		if prey == null and box < bal.castle_half + bal.enemy_moat_radius_add:
			# castle_slow is an amount of slow, not a factor (ARCHITECTURE 5.4)
			sp *= maxf(0.0, 1.0 - st.mods.get_field(&"castle_slow"))
		if e.slow_t > 0.0:
			sp *= maxf(0.0, 1.0 - e.slow)
		# the Warlord's aura: nearby enemies walk faster
		sp *= e.aura_sp
		# Golem: slows cannot take it below its floor. A freeze is not a slow and still stops it.
		if e.slow_floor > 0.0 and e.freeze_t <= 0.0:
			sp = maxf(sp, e.speed * e.slow_floor)
		e.x += dx / d * sp * dt
		e.y += dy / d * sp * dt
		# trees and rocks: they go around them, each on its own side so they do not pile up;
		# flyers pass over
		if e.fly == 0.0:
			SimCollision.avoid_solids(st.solids, e, e.r * bal.enemy_avoid_scale, dx / d, dy / d, sp * dt, 1 if e.id % 2 else -1)
			if not st.tool_solids.is_empty():
				_count_barricade(st, e)
	# simple separation
	var es: Array = st.enemies
	var n: int = es.size()
	# Positions, radii and the flyer flag are copied into flat arrays for the pass: this loop
	# is n squared pairs, and a pair that is nowhere near each other (nearly all of them) is
	# now turned away by two array reads and a box test before any square root. The pairs are
	# visited in the same order and a push is applied to the copy at once, so a later pair
	# sees exactly the positions it saw before; the records are written back after.
	var sx: PackedFloat64Array = _sep_x
	var sy: PackedFloat64Array = _sep_y
	var sr: PackedFloat64Array = _sep_r
	var sf: PackedByteArray = _sep_fly
	sx.resize(n)
	sy.resize(n)
	sr.resize(n)
	sf.resize(n)
	for i in range(n):
		var q = es[i]
		sx[i] = q.x
		sy[i] = q.y
		sr[i] = q.r
		sf[i] = 1 if q.fly != 0.0 else 0
	for i in range(n):
		var ax: float = sx[i]
		var ay: float = sy[i]
		var ar: float = sr[i]
		var af: int = sf[i]
		for j in range(i + 1, n):
			if af != sf[j]:
				continue
			var dx: float = sx[j] - ax
			var dy: float = sy[j] - ay
			var min_d: float = ar + sr[j]
			if absf(dx) >= min_d or absf(dy) >= min_d:
				continue
			var d: float = SimCollision.hypot(dx, dy)
			if d > 0.0 and d < min_d:
				var push: float = (min_d - d) / 2.0
				ax -= dx / d * push
				ay -= dy / d * push
				sx[j] += dx / d * push
				sy[j] += dy / d * push
		sx[i] = ax
		sy[i] = ay
	for i in range(n):
		var q = es[i]
		q.x = sx[i]
		q.y = sy[i]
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


## The body-steps a barricade stands in the way of, counted where the horde meets the wall. The
## test is the one `SimCollision.avoid_solids` pushes a body out with, so a body the wall is
## turning aside is a body this counts and one walking past it is not (T10.2). Nothing is
## counted on a run with no barricade standing, which is the reference a tool case is read
## against.
static func _count_barricade(st: SimState, e: SimState.EnemyState) -> void:
	var reach: float = e.r * st.bal.enemy_avoid_scale
	for b in st.tool_solids:
		var s: SimState.SolidState = b["solid"]
		if SimCollision.dist(e.x, e.y, s.x, s.y) <= s.r + reach + 1e-4:
			st.stats.barricade_blocks += 1
			return
