class_name Behaviours
extends RefCounted
## What an enemy's `Behaviour` rows do (docs/ARCHITECTURE.md 5.6). The consumer branches on
## the behaviour's `kind`, never on the enemy's id (agents.md 1.2).
##
## `dress` copies the numbers a step reads onto the enemy record once, at spawn, so the step
## reads a field and allocates nothing. A kind an enemy does not carry leaves its fields at
## their neutral zero, which is what keeps a run with none of these byte identical.
##
## | Kind | `value` | Fields on the record | Consumer |
## |---|---|---|---|
## | `leech` | share of the castle damage it deals that it heals back | `leech` | `Enemies.update_enemies`, at the castle hit |
## | `submerge` | | `sub_every` (interval), `sub_for` (duration), `sub_t` | `Behaviours.burrow_tick` |
## | `dive_tower` | | `hunts_tower` | `Enemies.update_enemies` and `Behaviours.hit_tower` |
## | (target `tower`) | | `hunts_tower` | the same: a sapper walks, a harpy flies |
## | `disable_tower` | towers per cast (0 reads as 1) | `dis_every` (interval), `dis_for` (duration), `dis_range` (radius, 0 is the whole field), `dis_n`, `dis_t` | `Behaviours.hex_tick` |
## | `raise_dead` | health share the raised stand up with | `rs_every` (interval), `rs_range` (radius), `rs_cap` (cap, 0 is no limit), `rs_hp`, `rs_n`, `rs_t` | `Behaviours.raise_tick` |
## | `slow_immune` | the speed factor slows cannot cut it below | `slow_floor` | `Enemies.update_enemies`, in the walk |


## Copy the behaviours of one kind onto a freshly spawned record.
static func dress(e: SimState.EnemyState, def: EnemyDef) -> void:
	e.hunts_tower = def.target == EnemyDef.Target.TOWER
	for b in def.behaviours:
		if b == null:
			continue
		match b.kind:
			Behaviour.Kind.LEECH:
				e.leech = b.value
			Behaviour.Kind.SLOW_IMMUNE:
				e.slow_floor = b.value
			Behaviour.Kind.DISABLE_TOWER:
				e.dis_every = b.interval
				e.dis_for = b.duration
				e.dis_n = maxi(1, int(b.value))
				e.dis_range = b.radius
				e.dis_t = b.interval
			Behaviour.Kind.RAISE_DEAD:
				e.rs_every = b.interval
				e.rs_range = b.radius
				e.rs_hp = b.value if b.value > 0.0 else 1.0
				e.rs_cap = int(b.cap)
				e.rs_t = b.interval
			Behaviour.Kind.DIVE_TOWER:
				e.hunts_tower = true
			Behaviour.Kind.SUBMERGE:
				# surfaced first, then under for `duration` of every `interval`
				e.sub_every = b.interval
				e.sub_for = b.duration
				e.sub_t = maxf(0.0, b.interval - b.duration)


## The burrow cycle: surfaced for the rest of the period, under for `duration`. A submerged
## enemy is untargetable (towers and helpers skip it) and does not attack, but it keeps
## walking, so the wave can still end.
static func burrow_tick(e: SimState.EnemyState, dt: float) -> void:
	if e.sub_every <= 0.0:
		return
	e.sub_t -= dt
	if e.sub_t > 0.0:
		return
	if e.submerged:
		e.submerged = false
		e.sub_t = maxf(0.0, e.sub_every - e.sub_for)
	else:
		e.submerged = true
		e.sub_t = e.sub_for


## The building closest to a point, or null when none stands.
static func nearest_tower(st: SimState, x: float, y: float, strongest: bool = false) -> SimState.BuildingState:
	var best: SimState.BuildingState = null
	var bd: float = INF
	for b in st.buildings:
		var d: float = SimCollision.dist(b.x, b.y, x, y)
		if strongest:
			# the highest level, the nearer of equals
			if best == null or b.level > best.level or (b.level == best.level and d < bd):
				bd = d
				best = b
			continue
		if d < bd:
			bd = d
			best = b
	return best


## One hit on a building. At zero health it is gone: it leaves the list, its upgrade plot goes
## with it, and nothing is refunded (port plan 3.7). The build plot stays spent, so a lost
## tower is a lost tower, not a rebuild. The coins on its table go with it.
static func hit_tower(st: SimState, b: SimState.BuildingState, dmg: float) -> void:
	b.hp -= dmg
	st.events.append({"type": &"tower_hit", "id": b.id})
	if b.hp > 0.0:
		return
	st.buildings.erase(b)
	var i: int = st.pads.size() - 1
	while i >= 0:
		if st.pads[i].building_id == b.id:
			st.pads.remove_at(i)
		i -= 1
	st.events.append({"type": &"tower_destroyed", "id": b.id, "x": b.x, "y": b.y})
	SimState.add_text(st, b.x, b.y, &"float.tower_lost", {"tower": b.type}, &"bad")
	SimState.add_sfx(st, &"base_hit", b.x, b.y)


## The hex: on its clock it switches off the `dis_n` nearest towers inside its reach for
## `dis_for` seconds. With no tower to hit the cast waits and goes off the moment one is in
## reach. A tower already switched off is not picked again, so a cast always costs the
## defence a tower it still had.
static func hex_tick(st: SimState, e: SimState.EnemyState, dt: float) -> void:
	if e.dis_every <= 0.0:
		return
	e.dis_t -= dt
	if e.dis_t > 0.0:
		return
	var cast: bool = false
	for i in range(e.dis_n):
		var pick: SimState.BuildingState = null
		var bd: float = INF
		for b in st.buildings:
			if b.disabled_t > 0.0:
				continue
			var d: float = SimCollision.dist(b.x, b.y, e.x, e.y)
			if e.dis_range > 0.0 and d > e.dis_range:
				continue
			if d < bd:
				bd = d
				pick = b
		if pick == null:
			break
		pick.disabled_t = e.dis_for
		cast = true
	if cast:
		e.dis_t = e.dis_every
		e.lunge = st.bal.enemy_lunge_cast
		SimState.add_sfx(st, &"hex_disable", e.x, e.y)


## A death goes in the ring, unless the body was raised or is a boss (a boss is not raised).
static func leave_corpse(st: SimState, e: SimState.EnemyState) -> void:
	var n: int = st.corpse_x.size()
	if n == 0 or e.raised or e.boss:
		return
	var i: int = st.corpse_head % n
	st.corpse_x[i] = e.x
	st.corpse_y[i] = e.y
	st.corpse_kind[i] = e.kind
	st.corpse_live[i] = true
	st.corpse_head += 1


## The necromancer: on its clock it raises the newest body within reach, as the kind that
## died, standing up with `rs_hp` of its health, up to `rs_cap` times in all. With no body in
## reach it waits and raises the moment one falls. A raised body never raises. The raised draws its speed jitter through
## the ordinary spawn stats (random site 4) and no spawn angle, so it adds no new site.
static func raise_tick(st: SimState, e: SimState.EnemyState, dt: float) -> void:
	if e.rs_every <= 0.0 or e.raised or (e.rs_cap > 0 and e.rs_n >= e.rs_cap):
		return
	e.rs_t -= dt
	if e.rs_t > 0.0:
		return
	var n: int = st.corpse_x.size()
	var seen: int = mini(n, st.corpse_head)
	for k in range(seen):
		var i: int = (st.corpse_head - 1 - k) % n
		if not st.corpse_live[i]:
			continue
		if e.rs_range > 0.0 and SimCollision.dist(st.corpse_x[i], st.corpse_y[i], e.x, e.y) > e.rs_range:
			continue
		st.corpse_live[i] = false
		Waves.spawn_raised(st, st.corpse_kind[i], st.corpse_x[i], st.corpse_y[i], e.rs_hp)
		e.rs_n += 1
		e.rs_t = e.rs_every
		e.lunge = st.bal.enemy_lunge_cast
		SimState.add_sfx(st, &"skeleton_raise", st.corpse_x[i], st.corpse_y[i])
		return


# --- boss mechanics (ARCHITECTURE 5.7) -----------------------------------------------------
#
# A boss mechanic reuses the fields an enemy behaviour fills, so one tick serves both. Read by
# `Behaviours.dress_boss` from `BossDef.mechanic` when the final boss spawns; a mini boss has
# no mechanic. `Mechanic.value` means:
#
# | Kind | `value` | `interval` | `duration` | `radius` | Reuses |
# |---|---|---|---|---|---|
# | `aura` | speed bonus (0.25) and `value2` damage bonus (0.15) for enemies inside `radius` of the boss | | | reach | `aura_*` |
# | `shield_while` | damage multiplier while a shieldbearer lives | | | | `shield` |
# | `armour` | flat armour | | | | `armour` |
# | `raise` | health share of the raised | seconds between raises | | reach | `raise_dead` |
# | `dive` | harpies a landing brings | | | | `dive_tower` |
# | `submerge` | | period | seconds under | | `submerge` |
# | `sapper_pairs` | extra sappers a sapper spawn brings | | | | `pair_extra` |
# | `disable_towers` | towers per cast | seconds between casts | seconds off | reach | `disable_tower` |
# | `drain` | share of all castle damage healed (0 reads as 1) | | | | `drain` |
# | `phases` | | | | | `Phase.at`, `speed_mult`, `damage_mult`, and `Phase.mechanics` applied on entry |


static func dress_boss(st: SimState, e: SimState.EnemyState) -> void:
	e.base_speed = e.speed
	e.base_dmg = e.dmg
	if st.boss_def == null or st.boss_def.mechanic == null:
		return
	apply_mechanic(st, e, st.boss_def.mechanic)


## One mechanic onto the boss. `phases` is handled by `phase_tick`, which calls this for each
## mechanic a phase carries when the boss enters it.
static func apply_mechanic(st: SimState, e: SimState.EnemyState, m: Mechanic) -> void:
	match m.kind:
		Mechanic.Kind.AURA:
			e.aura_r = m.radius
			e.aura_sp_b = m.value
			e.aura_dm_b = m.value2
			st.aura_on = true
		Mechanic.Kind.SHIELD_WHILE:
			e.shield = m.value
		Mechanic.Kind.ARMOUR:
			e.armour = m.value
		Mechanic.Kind.RAISE:
			e.rs_every = m.interval
			e.rs_range = m.radius
			e.rs_hp = m.value if m.value > 0.0 else 1.0
			e.rs_cap = 0
			e.rs_t = m.interval
		Mechanic.Kind.DIVE:
			e.hunts_tower = true
			e.dive_spawn = int(m.value)
			# the Queen flies as high as the kind that dives does, when its data says it flies
			var dive_kind: StringName = kind_with(st, Behaviour.Kind.DIVE_TOWER)
			if dive_kind != &"":
				e.fly = BalanceMath.enemy_def(st, dive_kind).fly_height
		Mechanic.Kind.SUBMERGE:
			e.sub_every = m.interval
			e.sub_for = m.duration
			e.sub_t = maxf(0.0, m.interval - m.duration)
		Mechanic.Kind.SAPPER_PAIRS:
			e.hunts_tower = true
			e.strongest = true
			st.pair_extra = maxi(1, int(m.value))
		Mechanic.Kind.DISABLE_TOWERS:
			e.dis_every = m.interval
			e.dis_for = m.duration
			e.dis_n = maxi(1, int(m.value))
			e.dis_range = m.radius
			e.dis_t = m.interval
		Mechanic.Kind.DRAIN:
			e.drain = m.value if m.value > 0.0 else 1.0
			st.drain_on = true


## Whether a shieldbearer is on the field: a living non-boss enemy with flat armour. Only a
## boss with a shield asks, so the scan is not on the ordinary hit path.
static func shield_up(st: SimState) -> bool:
	for o in st.enemies:
		if not o.dead and not o.boss and o.armour > 0.0:
			return true
	return false


## The phases: entering a phase sets the boss's speed and damage to the base times the phase's
## multipliers. Phases are entered in order as health falls and never left.
static func phase_tick(st: SimState, e: SimState.EnemyState) -> void:
	if st.boss_def == null or st.boss_def.mechanic == null or st.boss_def.mechanic.kind != Mechanic.Kind.PHASES:
		return
	var phases: Array[Phase] = st.boss_def.mechanic.phases
	var frac: float = e.hp / maxf(1.0, e.max_hp)
	while e.phase + 1 < phases.size() and frac <= phases[e.phase + 1].at:
		e.phase += 1
		e.speed = e.base_speed * phases[e.phase].speed_mult
		e.dmg = e.base_dmg * phases[e.phase].damage_mult
		for pm in phases[e.phase].mechanics:
			if pm != null and pm.kind != Mechanic.Kind.PHASES:
				apply_mechanic(st, e, pm)


## The enemy kind that carries a behaviour kind (or, for a tower-hunting kind, the target),
## lowest tier first so the choice never depends on dictionary order. Empty when none does.
static func kind_with(st: SimState, behaviour: int, hunts: bool = false) -> StringName:
	var best: EnemyDef = null
	for def in st.enemy_defs.values():
		var has: bool = hunts and def.target == EnemyDef.Target.TOWER
		for b in def.behaviours:
			if b != null and b.kind == behaviour:
				has = true
		if not has:
			continue
		if best == null or def.tier < best.tier or (def.tier == best.tier and String(def.id) < String(best.id)):
			best = def
	return best.id if best != null else &""


## Harpies that come down with the Queen, around where she landed.
static func dive_spawn(st: SimState, e: SimState.EnemyState) -> void:
	var kind: StringName = kind_with(st, Behaviour.Kind.DIVE_TOWER)
	if kind == &"" or e.dive_spawn <= 0:
		return
	for i in range(e.dive_spawn):
		var h: SimState.EnemyState = Waves.spawn_enemy(st, kind)
		h.x = e.x
		h.y = e.y


## The boss drains the castle: every hit any enemy lands on it heals the boss by a share.
static func drain_castle(st: SimState, taken: float) -> void:
	for o in st.enemies:
		if not o.dead and o.drain > 0.0:
			o.hp = minf(o.max_hp, o.hp + taken * o.drain)
			o.healed = st.bal.enemy_heal_flash


## The Warlord's aura: every other enemy inside the reach of a boss that has one walks faster
## and hits harder this step. Written onto each enemy so the walk and the hit read a number;
## 1.0 is no aura, and a step with no aura boss never comes here.
static func aura_tick(st: SimState) -> void:
	for o in st.enemies:
		o.aura_sp = 1.0
		o.aura_dm = 1.0
	for b in st.enemies:
		if b.dead or b.aura_r <= 0.0:
			continue
		for o in st.enemies:
			if o == b or o.dead or o.boss:
				continue
			if SimCollision.dist(o.x, o.y, b.x, b.y) <= b.aura_r:
				o.aura_sp = maxf(o.aura_sp, 1.0 + b.aura_sp_b)
				o.aura_dm = maxf(o.aura_dm, 1.0 + b.aura_dm_b)
