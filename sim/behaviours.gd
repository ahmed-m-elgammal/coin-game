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
static func nearest_tower(st: SimState, x: float, y: float) -> SimState.BuildingState:
	var best: SimState.BuildingState = null
	var bd: float = INF
	for b in st.buildings:
		var d: float = SimCollision.dist(b.x, b.y, x, y)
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
