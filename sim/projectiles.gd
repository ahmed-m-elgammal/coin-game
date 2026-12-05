class_name Projectiles
extends RefCounted
## System 5 of 7: shots in flight, their arc and their impact (ARCHITECTURE 7.1).
## Ported from the prototype's updateShots.
##
## A shot holds the id its target had when it was fired, not only the record: enemy records
## are pooled, so a reused record must not be mistaken for the enemy a shot was aimed at.


static func update_shots(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	for s in st.shots:
		if s.target != null and not s.target.dead and s.target.id == s.target_id:
			s.tx = s.target.x
			s.ty = s.target.y
			s.tz = bal.shot_target_z + s.target.fly
		var dx: float = s.tx - s.x
		var dy: float = s.ty - s.y
		var d: float = SimCollision.hypot(dx, dy)
		var step: float = s.speed * dt
		# height: interpolation plus a parabolic arc, higher for a cannonball
		var k: float = 1.0 - minf(1.0, d / maxf(s.dist0, 0.01))
		s.z = s.z0 + (s.tz - s.z0) * k + sin(k * PI) * s.arc
		if d <= step:
			s.done = true
			# the Alchemist's potion does its work where the flask lands, before the splash
			if s.potion != 0:
				HeroPerks.potion_land(st, s.potion, s.tx, s.ty)
			if s.splash > 0.0:
				st.events.append({"type": &"boom", "x": s.tx, "y": s.ty, "r": s.splash})
				for e in st.enemies:
					if e.fly == 0.0 and SimCollision.dist(e.x, e.y, s.tx, s.ty) < s.splash:
						Enemies.damage_enemy(st, e, s.dmg, s.from, s.source, s.damage_mod, s.boss_mod)
			elif s.target != null and not s.target.dead and s.target.id == s.target_id:
				var hit_target = s.target
				Enemies.damage_enemy(st, hit_target, s.dmg, s.from, s.source, s.damage_mod, s.boss_mod)
				# the piercing-bolt card: the player's arrow carries on into its neighbours
				if s.from == null and st.mods.get_field(&"pierce") > 0.0:
					var next: Array = st.sort_scratch
					next.clear()
					for e in st.enemies:
						if not e.dead and e != hit_target and SimCollision.dist(e.x, e.y, s.tx, s.ty) < bal.pierce_radius:
							next.append(e)
					Towers._sort_by_distance(st, next, s.tx, s.ty)
					var count: int = mini(int(st.mods.get_field(&"pierce")), next.size())
					for i in range(count):
						Enemies.damage_enemy(st, next[i], s.dmg, null, s.source, s.damage_mod, s.boss_mod)
		else:
			s.x += dx / d * step
			s.y += dy / d * step
	# finished shots leave in place, order preserved, and the record goes back on the free list
	var write: int = 0
	for read in range(st.shots.size()):
		var s = st.shots[read]
		if s.done:
			st.release_shot(s)
		else:
			if write != read:
				st.shots[write] = s
			write += 1
	st.shots.resize(write)
