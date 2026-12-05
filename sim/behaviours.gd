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
