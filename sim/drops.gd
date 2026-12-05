class_name Drops
extends RefCounted
## System 6 of 7: coins on the ground, their scatter and their landing (ARCHITECTURE 7.1).
## Ported from the prototype's updateDrops.


static func update_drops(st: SimState, dt: float) -> void:
	var bal: Balance = st.bal
	for c in st.drops:
		c.age += dt
		if c.z > 0.0 or c.vz > 0.0:
			c.vz -= bal.drop_gravity * dt
			c.z += c.vz * dt
			c.x += c.vx * dt
			c.y += c.vy * dt
			if c.z <= 0.0:
				c.z = 0.0
				c.vz = 0.0
				c.vx = 0.0
				c.vy = 0.0
				# a coin that lands inside the castle or a rock rolls out, or nobody could
				# ever pick it up
				SimCollision.push_out_of_castle(bal, c, bal.castle_half + bal.drop_castle_pad)
				SimCollision.avoid_solids(st.solids, c, bal.drop_roll_out_radius)
