class_name Helpers
extends RefCounted
## System 7 of 7: the dogs and the peons (ARCHITECTURE 7.1). Ported from the prototype's
## updateHelpers, moveTowards, waypoint use, deliver, goDeliver, attack, updateDog,
## updatePeon and collideHelpers.
##
## Navigation is deliberately the prototype's: walk straight at the goal, and if the straight
## line crosses the castle square, walk to the best corner first (SimCollision.waypoint).
## There is no pathfinding, and there must not be: the bench has to replay it exactly.

const TAU := 6.283185307179586


static func _radius(st: SimState, kind: StringName) -> float:
	return st.bal.helper_radius_dog if kind == &"dog" else st.bal.helper_radius_peon


## Walks a helper towards a point, around the castle and around the solids.
static func move_towards(st: SimState, h: SimState.HelperState, target_x: float, target_y: float, speed: float, stop_at: float, dt: float) -> void:
	var bal: Balance = st.bal
	h.moving = false
	h.goal = null
	# a goal touching or inside the castle is replaced by the nearest reachable point
	# one reusable point on the state, never a new one: this runs for every helper every step
	var goal: SimState.PointState = st.scratch_goal
	goal.x = target_x
	goal.y = target_y
	SimCollision.push_out_of_castle(bal, goal, bal.castle_half + bal.helper_goal_pad)
	var real_d: float = SimCollision.dist(h.x, h.y, goal.x, goal.y)
	if real_d <= stop_at or real_d < 0.01:
		return
	SimCollision.waypoint(bal, h.x, h.y, goal.x, goal.y)
	var dx: float = SimCollision.way_x() - h.x
	var dy: float = SimCollision.way_y() - h.y
	var d: float = SimCollision.hypot(dx, dy)
	if d < 0.01:
		return
	var step_len: float = minf(d, speed * dt)
	h.x += dx / d * step_len
	h.y += dy / d * step_len
	h.face_x = dx / d
	h.face_y = dy / d
	h.moving = true
	h.goal = [SimCollision.way_x(), SimCollision.way_y()]
	# safety net: never inside the castle
	SimCollision.push_out_of_castle(bal, h, bal.castle_half + bal.helper_body_pad)
	SimCollision.avoid_solids(st.solids, h, _radius(st, h.kind), dx / d, dy / d, step_len, 1 if h.id % 2 else -1)


static func deliver(st: SimState, h: SimState.HelperState) -> void:
	var p: SimState.PlayerState = st.player
	p.coins += h.carry
	st.stats.add_earned(String(h.kind), h.carry)
	var flies: int = mini(int(h.carry), st.bal.helper_deliver_flies)
	for i in range(flies):
		st.events.append({"type": &"coin_fly", "from_x": h.x, "from_y": h.y, "to_player": true})
	h.carry = 0.0


static func go_deliver(st: SimState, h: SimState.HelperState, speed: float, dt: float) -> void:
	h.mode = &"deliver"
	h.target_id = -1
	move_towards(st, h, st.player.x, st.player.y, speed, st.bal.helper_deliver_range * 0.6, dt)
	if SimCollision.dist(h.x, h.y, st.player.x, st.player.y) < st.bal.helper_deliver_range:
		deliver(st, h)
		h.mode = &"idle"


static func attack(st: SimState, h: SimState.HelperState, e: SimState.EnemyState, speed: float, dt: float) -> void:
	h.mode = &"attack"
	h.target_id = e.id
	var reach: float = e.r + st.bal.dog_reach_pad
	move_towards(st, h, e.x, e.y, speed, reach, dt)
	var d: float = SimCollision.dist(h.x, h.y, e.x, e.y)
	if d <= reach + 0.05:
		var denom: float = d if d != 0.0 else 1.0
		h.face_x = (e.x - h.x) / denom
		h.face_y = (e.y - h.y) / denom
		if h.atk_cd <= 0.0:
			# what a dog kills drops on the ground, not on a tower's table
			Enemies.damage_enemy(st, e, BalanceMath.helper_dmg(st.bal, h.kind, h.level) * st.tower_mult, null, "dog", &"wolf_dmg", &"wolf_boss_mult")
			h.atk_cd = st.bal.dog_atk_cd
			h.attack_t = st.bal.dog_attack_anim
			SimState.add_sfx(st, &"bite", h.x, h.y)


## The carry capacity of one helper: what its level gives, moved by the peon capacity card
## (Litter). The one reader of `peon_capacity` (T8.1); a dog's capacity is its level's alone.
static func capacity(st: SimState, h: SimState.HelperState) -> float:
	var cap: float = BalanceMath.helper_capacity(st.bal, h.kind, h.level)
	if h.kind != &"dog":
		cap *= st.mods.get_field(&"peon_capacity")
	return cap


## Tops the helpers up to what the deck says the run holds: what the kennels and huts brought,
## plus the ones the cards add (Kennel Master's `wolf_count`, apprentice's `free_peon`, Beacon's
## `helper_count`). Called when a card is picked and after a kennel or hut levels, never on the
## step: it constructs records, and a step allocates nothing.
static func sync_from_mods(st: SimState) -> void:
	var extra: int = int(round(st.mods.get_field(&"helper_count")))
	_top_up(st, &"dog", int(round(st.mods.get_field(&"wolf_count"))) + extra)
	_top_up(st, &"peon", int(round(st.mods.get_field(&"free_peon"))) + extra)


static func _top_up(st: SimState, kind: StringName, bonus: int) -> void:
	var level: int = int(st.helper_levels.get(String(kind), 0))
	var want: int = BalanceMath.helper_count(st.bal, kind, level) + bonus
	var have: int = 0
	var home_x: float = 0.0
	var home_y: float = 0.0
	var found: bool = false
	for h in st.helpers:
		if h.kind != kind:
			continue
		have += 1
		if not found:
			home_x = h.home_x
			home_y = h.home_y
			found = true
	if have >= want:
		return
	if not found:
		# no kennel or hut yet: the card's own helper waits by the castle
		home_x = st.bal.base_x + (st.bal.dog_home_offset_x if kind == &"dog" else st.bal.peon_home_offset_x)
		home_y = st.bal.base_y
	for i in range(have, want):
		var h := SimState.HelperState.new()
		h.id = SimState.take_id(st)
		h.kind = kind
		h.x = home_x + (st.bal.helper_spawn_offset_x if i % 2 else -st.bal.helper_spawn_offset_x)
		h.y = home_y + st.bal.helper_spawn_offset_y
		h.level = maxi(1, level)
		h.home_x = home_x
		h.home_y = home_y
		h.slot = i
		st.helpers.append(h)


## Conscription: raises peons on the spot, past what the huts brought, for the rest of the run.
## The one creator for conscripted peons and the one place `conscript_max` is enforced, so a
## second charge can never take the field past the cap. Returns how many it raised, which is
## what the tool's own counter reads (T10.2).
static func conscript(st: SimState, n: int) -> int:
	if n <= 0:
		return 0
	var have: int = 0
	for h in st.helpers:
		if h.kind == &"peon" and h.conscripted:
			have += 1
	var want: int = mini(n, maxi(0, st.bal.conscript_max - have))
	if want <= 0:
		return 0
	for i in range(want):
		var h: SimState.HelperState = SimState.HelperState.new()
		h.id = SimState.take_id(st)
		h.kind = &"peon"
		h.conscripted = true
		h.level = 1
		h.home_x = st.bal.base_x + st.bal.peon_home_offset_x
		h.home_y = st.bal.base_y
		h.x = h.home_x + (st.bal.helper_spawn_offset_x if i % 2 else -st.bal.helper_spawn_offset_x)
		h.y = h.home_y + st.bal.helper_spawn_offset_y
		h.slot = st.helpers.size() + i
		st.helpers.append(h)
	return want


static func update_dog(st: SimState, h: SimState.HelperState, dt: float, reserved: Dictionary, dogs_on: Dictionary) -> void:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	var cap: float = capacity(st, h)
	var speed: float = BalanceMath.helper_speed(bal, h.kind, h.level)
	if h.carry >= cap:
		go_deliver(st, h, speed, dt)
		return

	# 1) an enemy very close: bite it. At most `dog_per_enemy` dogs per enemy, and the one
	# already chasing it always counts as free
	var near = null
	var nd: float = bal.dog_aggro_range
	for e in st.enemies:
		var d: float = SimCollision.dist(h.x, h.y, e.x, e.y)
		if d < nd and _enemy_is_free(st, e, h, dogs_on):
			nd = d
			near = e
	if near != null:
		dogs_on[near.id] = int(dogs_on.get(near.id, 0)) + 1
		attack(st, h, near, speed, dt)
		return

	# 2) ground coins, skipping any another dog is already going for
	var coin = null
	for c in st.drops:
		if c.id == h.target_id and not c.taken:
			coin = c
			break
	if coin == null:
		var cd: float = INF
		for c in st.drops:
			if c.taken or c.z > bal.drop_rest_z or c.age < bal.coin_claim_age or reserved.has(c.id):
				continue
			var d: float = SimCollision.dist(h.x, h.y, c.x, c.y)
			if d < cd:
				cd = d
				coin = c
	if coin != null:
		h.mode = &"fetch"
		h.target_id = coin.id
		reserved[coin.id] = true
		move_towards(st, h, coin.x, coin.y, speed, 0.0, dt)
		if SimCollision.dist(h.x, h.y, coin.x, coin.y) < bal.helper_pickup_range:
			coin.taken = true
			h.carry += coin.worth
			h.target_id = -1
		return
	if h.carry > 0.0:
		go_deliver(st, h, speed, dt)
		return

	# 3) enemies near the player: hunt them
	var prey = null
	var pd: float = bal.dog_hunt_range
	for e in st.enemies:
		var d: float = SimCollision.dist(p.x, p.y, e.x, e.y)
		if d < pd and _enemy_is_free(st, e, h, dogs_on):
			pd = d
			prey = e
	if prey != null:
		dogs_on[prey.id] = int(dogs_on.get(prey.id, 0)) + 1
		attack(st, h, prey, speed, dt)
		return

	# 4) nothing to do: follow the player, each dog in its own spot behind it
	h.mode = &"idle"
	h.target_id = -1
	var a: float = atan2(-p.face_y, -p.face_x) + (float(h.slot) - bal.dog_follow_offset) * bal.dog_follow_spread
	var gx: float = p.x + cos(a) * bal.dog_follow_radius
	var gy: float = p.y + sin(a) * bal.dog_follow_radius
	var stop: float = 0.2 if SimCollision.dist(h.x, h.y, p.x, p.y) > bal.helper_follow_dist + float(h.slot) * bal.dog_follow_slot_step else INF
	move_towards(st, h, gx, gy, speed, stop, dt)


static func _enemy_is_free(st: SimState, e: SimState.EnemyState, h: SimState.HelperState, dogs_on: Dictionary) -> bool:
	if e.id == h.target_id:
		return true
	return int(dogs_on.get(e.id, 0)) < st.bal.dog_per_enemy


static func update_peon(st: SimState, h: SimState.HelperState, dt: float, peon_load: Dictionary) -> void:
	var bal: Balance = st.bal
	var cap: float = capacity(st, h)
	var speed: float = BalanceMath.helper_speed(bal, h.kind, h.level)
	if h.carry >= cap:
		go_deliver(st, h, speed, dt)
		return

	# the table it is already working, or the one with the most unclaimed loot
	var table = null
	for b in st.buildings:
		if b.id == h.target_id and b.table > 0.0:
			table = b
			break
	if table == null:
		var best_score: float = -INF
		for b in st.buildings:
			var free: float = b.table - float(peon_load.get(b.id, 0.0))
			if free <= 0.0:
				continue
			var score: float = free - SimCollision.dist(h.x, h.y, b.tx, b.ty) * bal.peon_score_dist
			if score > best_score:
				best_score = score
				table = b
	if table == null:
		if h.carry > 0.0:
			go_deliver(st, h, speed, dt)
			return
		# no work: wait at the hut's door, each in its own spot
		h.mode = &"idle"
		h.target_id = -1
		var ix: float = h.home_x + (float(h.slot) - bal.peon_idle_offset) * bal.peon_idle_spread
		var iy: float = h.home_y + bal.peon_idle_y + float(h.slot % 2) * bal.peon_idle_y_step
		move_towards(st, h, ix, iy, speed, 0.1, dt)
		if not h.moving:
			h.face_x = 0.0
			h.face_y = 1.0
		return
	h.mode = &"fetch"
	h.target_id = table.id
	peon_load[table.id] = float(peon_load.get(table.id, 0.0)) + (cap - h.carry)
	var sx: float = table.tx + float(h.slot % 3 - 1) * bal.peon_spot_spread
	var sy: float = table.ty + bal.peon_spot_y
	move_towards(st, h, sx, sy, speed, 0.05, dt)
	if SimCollision.dist(h.x, h.y, sx, sy) < bal.helper_table_range:
		h.face_x = 0.0
		h.face_y = -1.0
		h.acc += dt * BalanceMath.helper_table_rate(bal, h.level)
		var n: float = minf(minf(floor(h.acc), table.table), cap - h.carry)
		h.acc -= floor(h.acc)
		if n > 0.0:
			table.table -= n
			h.carry += n
			st.events.append({"type": &"coin_fly", "from_x": table.tx, "from_y": table.ty, "to_helper": h.id})


static func update_helpers(st: SimState, dt: float) -> void:
	var reserved: Dictionary = st.scratch_reserved
	var peon_load: Dictionary = st.scratch_load
	var dogs_on: Dictionary = st.scratch_dogs
	reserved.clear()
	peon_load.clear()
	dogs_on.clear()
	for h in st.helpers:
		h.atk_cd = maxf(0.0, h.atk_cd - dt)
		h.attack_t = maxf(0.0, h.attack_t - dt)
		if h.kind == &"dog":
			update_dog(st, h, dt, reserved, dogs_on)
		elif h.kind == &"falcon":
			update_falcon(st, h, dt)
		elif h.kind == &"skeleton":
			update_skeleton(st, h, dt)
		else:
			update_peon(st, h, dt, peon_load)
	collide_helpers(st)
	# a coin a dog picked up leaves the ground array here, in place and in order
	var write: int = 0
	for read in range(st.drops.size()):
		var c = st.drops[read]
		if c.taken:
			st.release_drop(c)
		else:
			if write != read:
				st.drops[write] = c
			write += 1
	st.drops.resize(write)


## Dogs and peons collide with each other and with the player; they do not push the player.
static func collide_helpers(st: SimState) -> void:
	var bal: Balance = st.bal
	var hs: Array = st.helpers
	var p: SimState.PlayerState = st.player
	for i in range(hs.size()):
		var a = hs[i]
		for j in range(i + 1, hs.size()):
			var b = hs[j]
			var dx: float = b.x - a.x
			var dy: float = b.y - a.y
			var d: float = SimCollision.hypot(dx, dy)
			var min_d: float = _radius(st, a.kind) + _radius(st, b.kind)
			if d < min_d:
				# in exactly the same spot: separate them in an arbitrary but stable direction
				var nx: float = dx / d if d > 1e-4 else cos(float(i + j))
				var ny: float = dy / d if d > 1e-4 else sin(float(i + j))
				var push: float = (min_d - d) / 2.0
				a.x -= nx * push
				a.y -= ny * push
				b.x += nx * push
				b.y += ny * push
		var dx: float = a.x - p.x
		var dy: float = a.y - p.y
		var d: float = SimCollision.hypot(dx, dy)
		var min_d: float = _radius(st, a.kind) + bal.helper_player_radius
		if d < min_d and d > 1e-4:
			a.x = p.x + dx / d * min_d
			a.y = p.y + dy / d * min_d
		SimCollision.push_out_of_castle(bal, a, bal.castle_half + bal.helper_body_pad)
		SimCollision.avoid_solids(st.solids, a, _radius(st, a.kind))


## The Falconer's falcon (T9.2). It flies straight at its target, ignoring solids because it is
## in the air, prefers a flyer when there is one, deals its damage per second, and leaves its
## mark on what it is on. The numbers come from the hero's signature and its two milestones.
static func update_falcon(st: SimState, h: SimState.HelperState, dt: float) -> void:
	var dps: float = HeroPerks.falcon_dps(st)
	var target = null
	var bd: float = INF
	var best_flyer = null
	var bf: float = INF
	for e in st.enemies:
		if e.dead or e.submerged:
			continue
		var d: float = SimCollision.dist(h.x, h.y, e.x, e.y)
		if e.fly != 0.0 and d < bf:
			bf = d
			best_flyer = e
		if d < bd:
			bd = d
			target = e
	# a flyer anywhere on the board comes first: that is what the falcon is for
	if best_flyer != null:
		target = best_flyer
		bd = bf
	if target == null:
		# no prey: circle home
		var hx: float = st.player.x
		var hy: float = st.player.y
		var dx0: float = hx - h.x
		var dy0: float = hy - h.y
		var d0: float = SimCollision.hypot(dx0, dy0)
		if d0 > 1.5:
			h.x += dx0 / d0 * st.bal.falcon_speed * dt
			h.y += dy0 / d0 * st.bal.falcon_speed * dt
			h.face_x = dx0 / d0
			h.face_y = dy0 / d0
		h.moving = d0 > 1.5
		return
	var dx: float = target.x - h.x
	var dy: float = target.y - h.y
	var d: float = SimCollision.hypot(dx, dy)
	if d > st.bal.falcon_reach:
		var step_len: float = minf(d, st.bal.falcon_speed * dt)
		h.x += dx / d * step_len
		h.y += dy / d * step_len
		h.moving = true
		h.face_x = dx / d
		h.face_y = dy / d
	else:
		h.moving = false
		h.target_id = target.id
		if dps > 0.0:
			Enemies.damage_enemy(st, target, dps * dt, null, "falcon")
		target.mark = maxf(target.mark, HeroPerks.falcon_mark(st))
		target.mark_t = maxf(target.mark_t, st.bal.falcon_mark_seconds)


## A raised skeleton (T9.2): it walks at the nearest enemy and cuts it for its damage per
## second. Since T9.3 the enemy side swings back (`Enemies.swing_at_helper`), so its health is a
## budget the run spends: it soaks the hits an enemy would otherwise put on the castle.
static func update_skeleton(st: SimState, h: SimState.HelperState, dt: float) -> void:
	var dps: float = HeroPerks.skeleton_dps(st)
	var target = null
	var bd: float = INF
	for e in st.enemies:
		if e.dead or e.submerged:
			continue
		var d: float = SimCollision.dist(h.x, h.y, e.x, e.y)
		if d < bd:
			bd = d
			target = e
	if target == null:
		h.moving = false
		return
	var dx: float = target.x - h.x
	var dy: float = target.y - h.y
	var d: float = SimCollision.hypot(dx, dy)
	var reach: float = target.r + st.bal.helper_radius_peon
	if d > reach:
		var step_len: float = minf(d, st.bal.skeleton_speed * dt)
		h.x += dx / d * step_len
		h.y += dy / d * step_len
		h.moving = true
		h.face_x = dx / d
		h.face_y = dy / d
	else:
		h.moving = false
		h.target_id = target.id
		if dps > 0.0:
			Enemies.damage_enemy(st, target, dps * dt, null, "skeleton")


## A helper that falls leaves the array where it stands, in place and in order: the survivor order
## is part of the simulation, so nothing here is swapped or reallocated. What replaces it is a
## later kill: `HeroPerks.skeleton_kill` raises one per `kills_per` kills, up to the same cap, so
## the cap is still enforced in the one place a skeleton is created.
static func kill_helper(st: SimState, h: SimState.HelperState) -> void:
	var write: int = 0
	for read in range(st.helpers.size()):
		var other = st.helpers[read]
		if other == h:
			continue
		if write != read:
			st.helpers[write] = other
		write += 1
	st.helpers.resize(write)
