class_name PlayerSim
extends RefCounted
## System 2 of 7: the player's walk, the automatic weapon, the coin magnet and the pads
## (ARCHITECTURE 7.1). Ported from the prototype's updatePlayer and completePad.

const TAU := 6.283185307179586


static func update_player(st: SimState, dt: float, dir_x: float, dir_y: float) -> void:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	# A tap on a plot sets a walk goal (T6.5, port plan 3.2). The stick always outranks it: any
	# input at all drops the goal, so the player is never fighting the hero for the wheel.
	if dir_x != 0.0 or dir_y != 0.0:
		p.goal_active = false
	elif p.goal_active:
		var gx: float = p.goal_x - p.x
		var gy: float = p.goal_y - p.y
		var glen: float = SimCollision.hypot(gx, gy)
		if glen <= bal.pad_tap_stop_radius or glen < 1e-6:
			p.goal_active = false
		else:
			dir_x = gx / glen
			dir_y = gy / glen
	var speed: float = p.speed * st.mods.get_field(&"hero_speed")
	# Coin Blade's charge runs down while the hero does anything else (T8.1)
	if st.coin_charge_t > 0.0:
		st.coin_charge_t = maxf(0.0, st.coin_charge_t - dt)
		if st.coin_charge_t == 0.0:
			st.coin_charge = 0.0
	p.x += dir_x * speed * dt
	p.y += dir_y * speed * dt
	# Longstride: every few seconds, a moving hero covers a few more tiles at once
	st.dash_t = maxf(0.0, st.dash_t - dt)
	var dash: float = st.mods.get_field(&"dash_distance")
	if dash > 0.0 and st.dash_t == 0.0 and (dir_x != 0.0 or dir_y != 0.0):
		st.dash_t = st.bal.dash_interval
		p.x += dir_x * dash
		p.y += dir_y * dash
	var m: float = SimCollision.hypot(dir_x, dir_y)
	p.moving = m > 0.1
	if p.moving:
		p.face_x = dir_x / m
		p.face_y = dir_y / m

	# the castle is a square and its corner turrets stick out, so it is a box, not a circle
	SimCollision.push_out_of_castle(bal, p, bal.castle_half + bal.player_radius)
	# and the buildings and the kennel and hut are circles: pushed out of each in turn, with
	# no intermediate list to allocate
	for b in st.buildings:
		_push_out_circle(p, b.x, b.y, bal.building_radius + bal.player_body_radius)
	for h in st.helpers:
		var home_r: float = bal.kennel_home_radius if h.kind == &"dog" else bal.hut_home_radius
		_push_out_circle(p, h.home_x, h.home_y, home_r + bal.player_body_radius)
	# trees, rocks, stumps and logs: walking straight into one slides you to a side
	if m > 0.1:
		SimCollision.avoid_solids(st.solids, p, bal.player_radius, dir_x / m, dir_y / m, speed * m * dt)
	else:
		SimCollision.avoid_solids(st.solids, p, bal.player_radius)
	# and the clearing has an edge
	var fx: float = p.x - bal.base_x
	var fy: float = p.y - bal.base_y
	var fd: float = SimCollision.hypot(fx, fy)
	if fd > bal.world_play_radius:
		p.x = bal.base_x + fx / fd * bal.world_play_radius
		p.y = bal.base_y + fy / fd * bal.world_play_radius

	_attack(st, dt)
	_magnet(st, dt)
	_pads_and_tables(st, dt)


## A tap on a plot: walk there and let the standing rule pay for it. Refused for a plot that
## is not open, so a tap on a finished tower or a locked plot does nothing.
static func set_walk_goal(st: SimState, x: float, y: float) -> void:
	var p: SimState.PlayerState = st.player
	if p == null:
		return
	p.goal_active = true
	p.goal_x = x
	p.goal_y = y


## The hero's weapon level multiplier: the documented level curve from `Balance.level_step`,
## capped at `Caps.hero_level_mult` (agents.md 1.5). The one place the cap is enforced, and the
## one place a hero's level turns into damage; T9.1 sets `hero_level` and reads nothing else.
static func weapon_mult(st: SimState) -> float:
	return level_mult(st.bal, st.hero_level)


## The same curve for any level, so the power index and the weapon read one rule.
static func level_mult(bal: Balance, level: int) -> float:
	var m: float = 1.0 + bal.level_step * float(maxi(0, level - 1))
	if bal.caps == null:
		return m
	return minf(m, bal.caps.hero_level_mult)


## Pushes a body out of one circle. `body` is any record with x and y.
static func _push_out_circle(body, cx: float, cy: float, min_d: float) -> void:
	var dx: float = body.x - cx
	var dy: float = body.y - cy
	var d: float = SimCollision.hypot(dx, dy)
	if d < min_d and d > 0.0:
		body.x = cx + dx / d * min_d
		body.y = cy + dy / d * min_d


## The multiplier a first hit on a full health enemy carries: 1 + the level 4 opening strike
## (Rogue, Ranger), or 1 for every other hero and every enemy already hurt. It is read where a
## hit is made, once for the slash and once for the arrow, so the passive means the first hit
## and not the first slash.
static func opening_mult(st: SimState, target) -> float:
	var bonus: float = _passive_value(st, HeroPerk.Kind.OPENING_STRIKE)
	if bonus <= 0.0 or target == null or target.hp < target.max_hp:
		return 1.0
	return 1.0 + bonus


## The weapon picks itself: sword when someone is in melee reach, bow otherwise.
static func _attack(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	# Quick Hands: both weapons cool down faster
	var rate: float = st.mods.get_field(&"hero_rate")
	# and the hero's own level, capped in weapon_mult
	var level: float = weapon_mult(st)
	p.cd -= dt
	p.active_cd = maxf(0.0, p.active_cd - dt)
	p.attack_t = maxf(0.0, p.attack_t - dt)
	if p.cd > 0.0:
		return
	var best = null
	var bd: float = INF
	for e in st.enemies:
		var d: float = SimCollision.dist(p.x, p.y, e.x, e.y) - e.r
		if d < bd:
			bd = d
			best = e
	if best == null:
		return
	# a hero whose primary weapon is the bow never swings: the melee branch is skipped and the
	# bow's reach is its only reach (HeroDef.primary)
	var bow_first: bool = st.hero != null and st.hero.primary == WeaponDef.Kind.BOW
	if bd < p.sword_range and not bow_first:
		# sword: melee, instant and strong
		var sword_dmg: float = p.sword_dmg * st.tower_mult * level
		# the level 4 opening strike (Rogue, Ranger): a first hit on a full health enemy lands
		# harder, and a hit is a slash or an arrow
		sword_dmg *= opening_mult(st, best)
		# a dash active leaves the next slash multiplied (Rogue's Shadowstep)
		if p.boost > 0.0:
			sword_dmg *= p.boost
			p.boost = 0.0
		Enemies.damage_enemy(st, best, sword_dmg, null, "sword", &"sword_dmg")
		# the hero's own cleave: a heavy sword also hits everyone inside its arc (Warden), and
		# its level 4 passive reaches further
		var cleave_r: float = p.sword_range + p.cleave_radius * (1.0 + _passive_value(st, HeroPerk.Kind.CLEAVE))
		if cleave_r > 0.0:
			for e in st.enemies:
				if e != best and SimCollision.dist(p.x, p.y, e.x, e.y) - e.r < cleave_r:
					Enemies.damage_enemy(st, e, sword_dmg * bal.hero_cleave_share, null, "sword", &"sword_dmg")
		# the whirlwind card: the slash also hits everyone else within reach. Its value is the
		# share of the sword hit the cleave deals, so level 1 is the whole hit and the level 7
		# card is a quarter more. `whirlwind_reach` is the card's own extra tiles on top of the
		# balance's pad, capped in the registry so a deck cannot swallow the board.
		var cleave: float = st.mods.get_field(&"whirlwind")
		if cleave > 0.0:
			var reach: float = p.sword_range + bal.whirlwind_reach_pad + st.mods.get_field(&"whirlwind_reach")
			var hit_more: int = 0
			for e in st.enemies:
				if e != best and SimCollision.dist(p.x, p.y, e.x, e.y) - e.r < reach:
					Enemies.damage_enemy(st, e, sword_dmg * cleave, null, "sword", &"sword_dmg")
					hit_more += 1
			if hit_more >= 1:
				st.stats.cleave_multi += 1
		p.weapon = &"sword"
		p.cd = p.sword_cd / rate
		p.attack_t = bal.player_sword_anim
		SimState.add_sfx(st, &"sword")
		p.target = [best.x, best.y]
	elif bd < p.bow_range:
		# bow: an arrow, weaker but long
		var shot: SimState.ShotState = fire_arrow(st, best)
		# the Alchemist's flask: a lobbed splash instead of an arrow, and every Nth flask is a
		# potion, alternating a castle heal and a freeze (T9.2)
		if st.hero != null and st.hero.alt != null and st.hero.alt.kind == WeaponDef.Kind.FLASK:
			shot.type = &"flask"
			shot.source = "flask"
			shot.splash = st.hero.alt.splash
			p.flask_n += 1
			shot.potion = HeroPerks.potion_for(st, p.flask_n)
		p.weapon = &"bow"
		p.cd = p.bow_cd / rate
		p.attack_t = bal.player_bow_anim
		SimState.add_sfx(st, &"bow")
		p.target = [best.x, best.y]


## Ground coins: the magnet pulls them in and the player picks them up.
static func _magnet(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	var write: int = 0
	for read in range(st.drops.size()):
		var c = st.drops[read]
		if c.z > bal.drop_rest_z or c.age < bal.drop_rest_age:
			if write != read:
				st.drops[write] = c
			write += 1
			continue
		var d: float = SimCollision.dist(p.x, p.y, c.x, c.y)
		# magnet_radius is extra tiles, not a factor (ARCHITECTURE 5.4)
		if d < p.magnet_radius + st.mods.get_field(&"magnet_radius"):
			var k: float = minf(1.0, dt * bal.magnet_pull_rate / maxf(d, bal.magnet_min_dist))
			c.x += (p.x - c.x) * k
			c.y += (p.y - c.y) * k
		if d < bal.player_pickup_range:
			p.coins += c.worth
			st.stats.add_earned("ground", c.worth)
			# Coin Blade's charge: every coin picked up is one, and the window restarts. The
			# count is kept whether or not the card is in the deck, so this file never reads
			# the field; CardMods.coin_dmg_bonus is its one reader.
			st.coin_charge += 1.0
			st.coin_charge_t = bal.coin_charge_seconds
			SimState.add_sfx(st, &"coin")
			st.release_drop(c)
			continue
		if write != read:
			st.drops[write] = c
		write += 1
	st.drops.resize(write)


## Loot tables and build plots: the player standing on one pays into it over time.
static func _pads_and_tables(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	var on_table = null
	for b in st.buildings:
		if b.table > 0.0 and SimCollision.dist(p.x, p.y, b.tx, b.ty) < bal.tower_table_pickup_radius:
			on_table = b
	var on_pad = null
	var pad_d: float = INF
	for pad in st.pads:
		if not pad.active:
			continue
		var d: float = SimCollision.dist(p.x, p.y, pad.x, pad.y)
		var reach: float = bal.pad_small_stand_radius if pad.small else bal.pad_stand_radius
		if d < reach and d < pad_d:
			pad_d = d
			on_pad = pad
	# you have to stand there for a moment before paying starts, so walking past costs nothing
	if on_pad != null and on_pad.id == st.pad_dwell_id:
		st.pad_dwell += dt
	else:
		st.pad_dwell_id = on_pad.id if on_pad != null else -1
		st.pad_dwell = 0.0
	if on_pad != null and st.pad_dwell < HeroPerks.pad_delay(st):
		on_pad = null

	if on_table != null:
		st.transfer_acc += dt * maxf(bal.transfer_table_base, on_table.table * bal.transfer_table_mult)
		var n: float = minf(floor(st.transfer_acc), on_table.table)
		st.transfer_acc -= floor(st.transfer_acc)
		if n > 0.0:
			on_table.table -= n
			p.coins += n
			st.stats.add_earned("table", n)
			st.events.append({"type": &"coin_fly", "from_x": on_table.tx, "from_y": on_table.ty, "to_player": true})
			SimState.add_sfx(st, &"coin")
	elif on_pad != null and p.coins > 0.0 and on_pad.cool <= 0.0:
		var left: float = on_pad.cost - on_pad.paid
		st.transfer_acc += dt * HeroPerks.pad_rate_mult(st) * maxf(bal.transfer_pad_base, left * bal.transfer_pad_mult)
		var n: float = minf(minf(floor(st.transfer_acc), p.coins), left)
		st.transfer_acc -= floor(st.transfer_acc)
		if n > 0.0:
			p.coins -= n
			on_pad.paid += n
			st.stats.add_spent(String(on_pad.kind), n)
			st.events.append({"type": &"coin_fly", "from_x": p.x, "from_y": p.y, "to_pad": on_pad.id})
			SimState.add_sfx(st, &"pay")
			if on_pad.paid >= on_pad.cost:
				complete_pad(st, on_pad)
	else:
		st.transfer_acc = 0.0
	for pad in st.pads:
		pad.cool = maxf(0.0, pad.cool - dt)


## A plot finished paying: it becomes a tower, an upgrade, a power level, a repair, a forge
## or a helper. One branch per pad kind, and the kind is a data field (agents.md 1.2).
static func complete_pad(st: SimState, pad: SimState.PadState) -> void:
	var bal: Balance = st.bal
	if pad.kind == &"build":
		pad.active = false
		pad.done = true
		var start: int = BalanceMath.tower_start_level(bal, pad.cost)
		var b := SimState.BuildingState.new()
		b.id = SimState.take_id(st)
		b.type = pad.tower_type
		b.x = pad.x
		b.y = pad.y
		b.tx = pad.x + bal.tower_table_offset_x
		b.ty = pad.y + bal.tower_table_offset_y
		b.cd = bal.tower_initial_cd
		b.level = start
		b.start_level = start
		b.base_cost = pad.cost
		b.hp = bal.tower_hp
		st.buildings.append(b)
		st.built += 1
		st.events.append({"type": &"built", "id": b.id})
		if start > 1:
			SimState.add_text(st, pad.x, pad.y, &"float.built_level", {"tower": pad.tower_type, "n": start}, &"good")
		else:
			SimState.add_text(st, pad.x, pad.y, &"float.built", {"tower": pad.tower_type}, &"good")
		Towers.add_upgrade_pad(st, b)
		Waves.update_unlocks(st)
		return
	if pad.kind == &"upgrade":
		var b = null
		for candidate in st.buildings:
			if candidate.id == pad.building_id:
				b = candidate
				break
		if b == null:
			return
		b.level += 1
		b.stats_dirty = true
		st.stats.upgrades_bought += 1
		st.events.append({"type": &"tower_upgraded", "id": b.id})
		SimState.add_text(st, b.x, b.y, &"float.tower_level", {"n": b.level}, &"good")
		pad.paid = 0.0
		pad.level += 1
		pad.cool = bal.pad_cool_upgrade
		if b.level >= bal.tower_max_level:
			pad.active = false
			pad.done = true
		else:
			pad.list_cost = BalanceMath.tower_upgrade_cost(bal, b.base_cost, b.level - b.start_level)
			pad.cost = Pads.cost_of(st, pad.list_cost, true)
			st.events.append({"type": &"pad_upgraded", "id": pad.id})
		return
	pad.level += 1
	if pad.kind == &"power":
		st.player.sword_dmg *= bal.player_power_mult
		st.player.bow_dmg *= bal.player_power_mult
		SimState.add_text(st, pad.x, pad.y, &"float.power",
			{"sword": st.player.sword_dmg * st.tower_mult, "bow": st.player.bow_dmg * st.tower_mult}, &"good")
	elif pad.kind == &"repair":
		st.base_max += bal.repair_hp_add
		st.base_hp = st.base_max
		st.castle_level = mini(bal.castle_level_max, 1 + pad.level)
		SimState.add_text(st, pad.x, pad.y, &"float.repaired", {}, &"good")
	elif pad.kind == &"kennel" or pad.kind == &"peon":
		_add_helpers(st, pad)
	elif pad.kind == &"forge":
		st.tower_mult *= bal.forge_mult
		for b in st.buildings:
			b.stats_dirty = true
		SimState.add_text(st, pad.x, pad.y, &"float.forge", {"n": st.tower_mult}, &"good")
	pad.paid = 0.0
	pad.list_cost = ceil(pad.list_cost * pad.repeat_cost_mult)
	pad.cost = Pads.cost_of(st, pad.list_cost)
	pad.cool = bal.pad_cool_repeat
	st.events.append({"type": &"pad_upgraded", "id": pad.id})
	if pad.level == 1:
		st.built += 1
		Waves.update_unlocks(st)


## A kennel or a hut level: every level brings one more unit and improves all of them.
static func _add_helpers(st: SimState, pad: SimState.PadState) -> void:
	var bal: Balance = st.bal
	var kind: StringName = pad.helper_kind
	var level: int = pad.level
	var home_x: float = pad.x + (bal.dog_home_offset_x if kind == &"dog" else bal.peon_home_offset_x)
	var home_y: float = pad.y
	var group: Array = []
	for h in st.helpers:
		if h.kind == kind:
			group.append(h)
	for h in group:
		h.level = level
	var want: int = BalanceMath.helper_count(bal, kind, level)
	for i in range(group.size(), want):
		var h := SimState.HelperState.new()
		h.id = SimState.take_id(st)
		h.kind = kind
		h.x = home_x + (bal.helper_spawn_offset_x if i % 2 else -bal.helper_spawn_offset_x)
		h.y = home_y + bal.helper_spawn_offset_y
		h.level = level
		h.home_x = home_x
		h.home_y = home_y
		h.slot = i
		st.helpers.append(h)
	st.helper_levels[String(kind)] = level
	Helpers.sync_from_mods(st)
	if level == 1:
		SimState.add_text(st, pad.x, pad.y, &"float.helper_new", {"helper": kind}, &"good")
	else:
		SimState.add_text(st, pad.x, pad.y, &"float.helpers", {"helper": kind, "n": level, "count": want}, &"good")


# --- the hero's perks (T9.1) ------------------------------------------------------------

## The value of the hero's level 4 passive, when it is the kind asked for and the hero is level
## 4 or higher; 0 otherwise. The one place a passive value is read.
static func _passive_value(st: SimState, kind: HeroPerk.Kind) -> float:
	if st.hero == null or st.hero.passive == null:
		return 0.0
	if st.hero_level < st.bal.hero_passive_level:
		return 0.0
	if st.hero.passive.kind != kind:
		return 0.0
	return st.hero.passive.value


## Whether the level 7 active can fire now: the hero has one, the data flag lets the run show
## its button, the hero is level 7, and the cooldown is up. The HUD asks this to draw the
## button and `activate` asks it before spending the cooldown.
static func active_ready(st: SimState) -> bool:
	if st == null or st.hero == null or st.player == null:
		return false
	if not st.hero.active_button or st.hero.active == null:
		return false
	if st.hero.active.kind == HeroPerk.Kind.NONE:
		return false
	if st.hero_level < st.bal.hero_active_level:
		return false
	return st.player.active_cd <= 0.0


## Fires the hero's active. Returns false when nothing fired, so the button can leave the
## cooldown alone. The cooldown starts here, in the one place the active is spent.
static func activate(st: SimState) -> bool:
	if not active_ready(st):
		return false
	var perk: HeroPerk = st.hero.active
	# Every kind says whether it fired. A button that spends its cooldown on nothing is worse
	# than a button that does not fire at all, so the cooldown is charged after the effect.
	var fired: bool = true
	match perk.kind:
		HeroPerk.Kind.DASH:
			_dash(st, perk)
		HeroPerk.Kind.SLOW_AURA:
			_slow_around(st, perk)
		HeroPerk.Kind.VOLLEY:
			fired = _volley(st, perk)
		HeroPerk.Kind.FALCON:
			fired = HeroPerks.falcon_mark_now(st)
		HeroPerk.Kind.TOWER_AURA:
			fired = HeroPerks.banner_raise(st)
		HeroPerk.Kind.POTION:
			fired = HeroPerks.potion_throw(st)
		HeroPerk.Kind.SKELETONS:
			fired = HeroPerks.skeleton_raise_now(st)
		_:
			fired = false
	if not fired:
		return false
	st.player.active_cd = st.bal.active_cooldown
	if perk.sfx != &"":
		SimState.add_sfx(st, perk.sfx)
	return true


## One arrow at `target`, with the hero's own bow damage, its flight and its arc. The bow and
## the Ranger's volley both come through here, so a volley arrow is the same arrow and the
## active adds a shape, not a weapon (T9.2, T9.4).
static func fire_arrow(st: SimState, target) -> SimState.ShotState:
	var bal: Balance = st.bal
	var p: SimState.PlayerState = st.player
	var shot: SimState.ShotState = st.acquire_shot()
	shot.id = SimState.take_id(st)
	shot.type = &"bow"
	shot.source = "bow"
	shot.x = p.x
	shot.y = p.y
	shot.z = bal.player_shot_z
	shot.z0 = bal.player_shot_z
	shot.dist0 = SimCollision.dist(p.x, p.y, target.x, target.y)
	shot.target = target
	shot.target_id = target.id
	shot.tx = target.x
	shot.ty = target.y
	shot.tz = bal.shot_target_z + target.fly
	shot.speed = bal.bow_speed
	shot.dmg = p.bow_dmg * st.tower_mult * weapon_mult(st) * opening_mult(st, target)
	shot.splash = 0.0
	shot.from = null
	shot.arc = bal.player_shot_arc
	st.shots.append(shot)
	return shot


## The Ranger's volley: one arrow at each of the nearest enemies inside the perk's radius, up
## to the perk's arrow count. The arrows are the bow's own (`fire_arrow`), so a volley arrow hits
## for what a bow arrow hits; the active adds reach and a count, not damage. False when nothing
## is in reach, so the button does not spend its cooldown on an empty field.
static func _volley(st: SimState, perk: HeroPerk) -> bool:
	var arrows: int = maxi(1, int(round(HeroPerks.param(perk, 0, 1.0))))
	var radius: float = HeroPerks.param(perk, 1, st.player.bow_range)
	if radius <= 0.0:
		radius = st.player.bow_range
	var picked: Array = []
	while picked.size() < arrows:
		var best = null
		var bd: float = INF
		for e in st.enemies:
			if e.dead or e.submerged or picked.has(e):
				continue
			var d: float = SimCollision.dist(st.player.x, st.player.y, e.x, e.y) - e.r
			if d < bd:
				bd = d
				best = e
		if best == null or bd > radius:
			break
		picked.append(best)
	if picked.is_empty():
		return false
	for target in picked:
		fire_arrow(st, target)
	st.player.weapon = &"bow"
	return true


## Shadowstep: the hero steps up to `value` tiles toward the nearest enemy and the next slash
## lands for `radius` times the hit.
static func _dash(st: SimState, perk: HeroPerk) -> void:
	var p: SimState.PlayerState = st.player
	var best = null
	var bd: float = INF
	for e in st.enemies:
		var d: float = SimCollision.dist(p.x, p.y, e.x, e.y)
		if d < bd:
			bd = d
			best = e
	p.boost = maxf(1.0, perk.radius)
	if best == null or bd <= 0.0:
		return
	var step: float = minf(perk.value, bd)
	p.x += (best.x - p.x) / bd * step
	p.y += (best.y - p.y) / bd * step


## Shout: everything inside `radius` moves at `value` of its speed for `duration` seconds. It
## reuses the slow the moat and Suppressing Fire already write, so the step reads it once.
static func _slow_around(st: SimState, perk: HeroPerk) -> void:
	var p: SimState.PlayerState = st.player
	var amount: float = clampf(1.0 - perk.value, 0.0, 1.0)
	for e in st.enemies:
		if SimCollision.dist(p.x, p.y, e.x, e.y) - e.r < perk.radius:
			e.slow = maxf(e.slow, amount)
			e.slow_t = maxf(e.slow_t, perk.duration)
