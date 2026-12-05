class_name Towers
extends RefCounted
## System 4 of 7: towers pick a target and fire (ARCHITECTURE 7.1). Ported from the
## prototype's updateBuildings, addUpgradePad and towerStats.

const TAU := 6.283185307179586


static func update_buildings(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	# the hero's own repeating mechanic (the Tinker's repair pulse) runs with the towers, which
	# is the only system that owns a building's health
	HeroPerks.repair_tick(st, dt)
	HeroPerks.banner_tick(st, dt)
	var m: CardMods = st.mods
	# the deck's tower fields, read once per step: they are the same for every tower
	var focus: float = m.get_field(&"focus_dmg")
	var aura: float = m.get_field(&"tower_aura")
	var chain: int = int(round(m.get_field(&"chain_shots")))
	var rain_shots: int = int(round(m.get_field(&"arrow_rain_shots")))
	# Arrow Rain states both numbers now: how many arrows the volley is, and how often it
	# comes. A card that states no interval leaves the balance's value in charge.
	var rain_every: int = int(round(m.get_field(&"arrow_rain_every")))
	if rain_every < int(EffectFields.floor_of(&"arrow_rain_every")):
		rain_every = bal.arrow_rain_every
	for b in st.buildings:
		# the level ladder, the deck and the forge multiplier change the stats, and nothing
		# else does: recompute only when one of them moved
		if b.stats_dirty:
			BalanceMath.tower_stats_into(st, b, st.tower_mult)
		# a hexed tower is off: its clock does not run and it picks no target
		if b.disabled_t > 0.0:
			b.disabled_t = maxf(0.0, b.disabled_t - dt)
			continue
		b.cd -= dt
		if b.cd > 0.0:
			continue
		# 1) an enemy inside the tower's range, the one closest to the castle
		# 2) otherwise anything attacking the castle: every tower reaches the castle
		var castle_reach: float = SimCollision.hypot(b.x - bal.base_x, b.y - bal.base_y) + bal.base_half + bal.tower_castle_margin
		# Focus Fire: with the card on, a tower takes the healthiest enemy in range instead of
		# the one closest to the castle, and hits it harder
		var best = null
		var bd: float = INF
		var backup = null
		var bk: float = INF
		for e in st.enemies:
			if e.fly != 0.0 and not b.s_hits_flyers:
				continue
			# a burrower is under the ground to every tower but the one that reveals it
			if e.submerged and not b.s_reveal:
				continue
			var d: float = SimCollision.dist(b.x, b.y, e.x, e.y)
			var db: float = SimCollision.hypot(e.x - bal.base_x, e.y - bal.base_y)
			if d < b.s_range:
				if focus > 1.0:
					if e.hp > bd:
						bd = e.hp
						best = e
				elif db < bd:
					bd = db
					best = e
			elif e.attacking and d < castle_reach and db < bk:
				bk = db
				backup = e
		if best == null:
			best = backup
		if best == null:
			continue
		b.cd = b.s_interval
		# the damage the deck adds on top of the tower's own stats: Focus Fire's bonus on the
		# target it picked, and Rally Cry's aura around the hero
		var scale: float = focus if focus > 1.0 else 1.0
		if aura > 1.0 and SimCollision.dist(b.x, b.y, st.player.x, st.player.y) <= bal.tower_aura_radius:
			scale *= aura
		# the Bannerlord's aura is the same idea from the hero rather than a card, and it is
		# read here so a tower has one place that decides its multiplier
		scale *= HeroPerks.tower_aura(st, b)
		var ax: float = best.x - b.x
		var ay: float = best.y - b.y
		var am: float = SimCollision.hypot(ax, ay)
		if am == 0.0:
			am = 1.0
		b.aim_x = ax / am
		b.aim_y = ay / am
		SimState.add_sfx(st, b.s_sfx, b.x, b.y)
		_fire(st, b, best, scale)
		# the arrow-rain card turns every fourth archer shot into a volley; the reworked card
		# states how many arrows that volley is, and the prototype's three is the fallback
		b.volley += 1
		# Every `rain_every` shots an archer tower fires a volley: the card's own arrow count when
		# the deck holds Arrow Rain, and `arrow_rain_baseline_shots` when it does not. The
		# baseline is the floor the tower's numbers were tuned at, so a deck with no card fires
		# one extra arrow every fourth shot rather than falling below what the tower is worth.
		if b.s_arrow_rain and b.volley % maxi(2, rain_every) == 0:
			var others: Array = st.sort_scratch
			others.clear()
			for e in st.enemies:
				if e != best and not e.submerged and SimCollision.dist(b.x, b.y, e.x, e.y) < b.s_range:
					others.append(e)
			_sort_by_distance(st, others, b.x, b.y)
			var volley: int = rain_shots if rain_shots > 0 else maxi(2, bal.arrow_rain_baseline_shots)
			for i in range(1, volley):
				var target = others[i - 1] if others.size() >= i else best
				_fire(st, b, target, scale)
		# ChainPowder: every fourth shot fires twice
		if chain > 0 and b.volley % bal.chain_every == 0:
			_fire(st, b, best, scale)


## One volley from a tower: the shot the tower always fires, plus the extra arrows Twin Nock
## adds. The extra arrows carry `Balance.multi_shot_share` of the shot, which is what makes a
## two-arrow card a damage card rather than a doubling.
static func _fire(st: SimState, b: SimState.BuildingState, e: SimState.EnemyState, scale: float = 1.0) -> void:
	_spawn_shot(st, b, e, scale)
	st.stats.arrows += 1
	var extra: int = int(round(st.mods.get_field(&"multi_shot")))
	for i in range(extra):
		_spawn_shot(st, b, e, scale * st.bal.multi_shot_share)


static func _spawn_shot(st: SimState, b: SimState.BuildingState, e: SimState.EnemyState, scale: float) -> void:
	var shot: SimState.ShotState = st.acquire_shot()
	shot.id = SimState.take_id(st)
	shot.type = b.type
	shot.source = String(b.type)
	shot.x = b.x
	shot.y = b.y
	shot.z = b.s_muzzle
	shot.z0 = b.s_muzzle
	shot.dist0 = SimCollision.dist(b.x, b.y, e.x, e.y)
	shot.target = e
	shot.target_id = e.id
	shot.tx = e.x
	shot.ty = e.y
	shot.tz = st.bal.shot_target_z + e.fly
	shot.speed = b.s_speed
	shot.dmg = b.s_dmg * scale
	shot.splash = b.s_splash
	shot.from = b
	shot.damage_mod = b.s_damage_mod
	shot.boss_mod = b.s_boss_mod
	shot.arc = b.s_arc
	st.shots.append(shot)


## Stable sort by distance from a point, in place in the caller's scratch array: the
## prototype's Array.sort is stable and the arrow-rain card fires at the first two, so a tie
## must resolve the same way. An insertion sort keeps that order and allocates nothing.
static func _sort_by_distance(st: SimState, items: Array, x: float, y: float) -> void:
	for i in range(1, items.size()):
		var cur = items[i]
		var d: float = SimCollision.dist(x, y, cur.x, cur.y)
		var j: int = i - 1
		while j >= 0 and SimCollision.dist(x, y, items[j].x, items[j].y) > d:
			items[j + 1] = items[j]
			j -= 1
		items[j + 1] = cur


## Every tower gets a small upgrade plot next to it, on the first free spot.
static func add_upgrade_pad(st: SimState, b: SimState.BuildingState) -> void:
	var bal: Balance = st.bal
	var occupied: Array = []
	for entry in st.pad_ring:
		occupied.append({"x": entry.x, "y": entry.y, "r": bal.pad_radius})
		if entry.kind_id() == &"build":
			occupied.append({"x": entry.x + bal.tower_table_offset_x, "y": entry.y + bal.tower_table_offset_y, "r": bal.pad_table_radius})
		var helper: StringName = entry.helper_id()
		if helper == &"dog":
			occupied.append({"x": entry.x + bal.dog_home_offset_x, "y": entry.y, "r": bal.pad_kennel_radius})
		elif helper == &"peon":
			occupied.append({"x": entry.x + bal.peon_home_offset_x, "y": entry.y, "r": bal.pad_peon_radius})
	for p in st.pads:
		if p.small:
			occupied.append({"x": p.x, "y": p.y, "r": bal.pad_upgrade_radius})

	var spot: Array = []
	var radii: Array = [bal.tower_upgrade_pad_radius_min, bal.tower_upgrade_pad_radius_mid, bal.tower_upgrade_pad_radius_max]
	for r in radii:
		for k in range(bal.tower_upgrade_pad_angles):
			if not spot.is_empty():
				break
			var a: float = float(k) / float(bal.tower_upgrade_pad_angles) * TAU + bal.tower_upgrade_pad_angle_offset
			var x: float = b.x + cos(a) * float(r)
			var y: float = b.y + sin(a) * float(r)
			if _spot_is_free(bal, occupied, x, y):
				spot = [x, y]
		if not spot.is_empty():
			break
	if spot.is_empty():
		spot = [b.x + bal.tower_upgrade_fallback_x, b.y + bal.tower_upgrade_fallback_y]

	var pad := SimState.PadState.new()
	pad.id = SimState.take_id(st)
	pad.kind = &"upgrade"
	pad.x = spot[0]
	pad.y = spot[1]
	pad.list_cost = BalanceMath.tower_upgrade_cost(bal, b.base_cost, 0)
	pad.cost = Pads.cost_of(st, pad.list_cost, true)
	pad.unlock = 0
	pad.repeat = true
	pad.active = true
	pad.cool = bal.pad_cool_upgrade_pad
	pad.building_id = b.id
	pad.small = true
	st.pads.append(pad)


static func _spot_is_free(bal: Balance, occupied: Array, x: float, y: float) -> bool:
	if SimCollision.hypot(x - bal.base_x, y - bal.base_y) >= bal.world_play_radius - bal.tower_upgrade_pad_play_margin:
		return false
	if maxf(absf(x - bal.base_x), absf(y - bal.base_y)) <= bal.base_half + bal.tower_upgrade_pad_base_margin:
		return false
	for o in occupied:
		if SimCollision.dist(x, y, float(o["x"]), float(o["y"])) < float(o["r"]):
			return false
	return true
