extends SceneTree
## Where the simulation step's time goes, by system, over one fixed seeded run.
##
##   godot --headless --path . --script tools/sim_profile.gd -- --seed 2026 --steps 72000
##   ... -- --balance count_per_wave=8   # the crowd case: tests/bench/cases/crowd90.json
##
## `--crowd N` holds N live enemies from wave 10 on, topped up through the simulation's own
## spawner (Waves.spawn_enemy) on a ring around the castle, and makes the castle unkillable so
## the run lasts. It is a harness stress, not a gameplay change: it is how a 90 enemy tier is
## measured before one is authored. Same seed, same autopilot, so it can be re-run.
##
## `--balance k=v,k=v` sets Balance numbers on this run only, the same override a bench case's
## "balance" block applies, so the crowd case and this tool play the same run.
##
## `--player idle|naive|autopilot` picks who is playing, so the same seeded run answers "how far
## does a player who is not playing get" as well as the timing question:
##   idle       no stick input and no purchases; the card sheet's own auto-pick takes the left
##              card, which is what the game does when nobody taps it
##   naive      walks at the nearest enemy the way the autopilot does, buys the cheapest
##              affordable plot that is not a repair, buys no tools, takes the left card
##   autopilot  SimAutopilot.steer, .economy and .resolve_offer: the run the bench plays
## `--deck starter` opens the run with the content's starting deck, the way the game does, so
## the card offers fire and the profiles that take them are measured with them. Default: no
## deck, which is the run this tool has always timed.
## Default autopilot, so the timing numbers are the ones this tool always reported.
##
## Replays Sim.step's own call list with a timer round each system, driven by the bench
## autopilot, so the run is the one the bench plays. Reports avg / p99 / max in microseconds
## per system, the whole step, and the peak object counts. It measures; it asserts nothing.
## The budget is ARCHITECTURE 12: a step under 2 ms at wave 20 (2000 us).

const Autopilot = preload("res://sim/autopilot.gd")
const BUDGET_US := 2000.0
const SYSTEMS := ["waves", "player", "enemies", "towers", "shots", "drops", "helpers", "autopilot"]


func _initialize() -> void:
	var seed_value := 2026
	var steps := 72000
	var args := OS.get_cmdline_user_args()
	var bal: Balance = null
	var crowd := 0
	var threat := 0
	var player := "autopilot"
	var starter := false
	for i in range(args.size() - 1):
		if args[i] == "--seed":
			seed_value = int(args[i + 1])
		if args[i] == "--steps":
			steps = int(args[i + 1])
		if args[i] == "--threat":
			threat = int(args[i + 1])
		if args[i] == "--player":
			player = args[i + 1]
		if args[i] == "--deck":
			starter = args[i + 1] == "starter"
		if args[i] == "--crowd":
			crowd = int(args[i + 1])
		if args[i] == "--balance":
			bal = Sim.balance().duplicate()
			for pair in args[i + 1].split(","):
				var kv := pair.split("=")
				bal.set(kv[0], float(kv[1]))
	var deck: Array = Cards.starter_deck(Sim.catalog().cards) if starter else []
	var st: SimState = Sim.create(seed_value, threat, deck, bal)
	var dt: float = Sim.step_dt(st)
	var steer := PackedFloat64Array([0.0, 0.0])
	var cols := {}
	for s in SYSTEMS:
		cols[s] = PackedFloat64Array()
	var total := PackedFloat64Array()
	var peak := {"enemies": 0, "shots": 0, "drops": 0, "helpers": 0, "buildings": 0}
	var ran := 0
	var slow: Array = []
	var prev_enemies := 0
	if crowd > 0:
		st.base_hp = 1.0e9
		st.base_max = 1.0e9
	var ring := 0
	for n in range(steps):
		if st.over:
			break
		if crowd > 0 and st.wave >= 10:
			while st.enemies.size() < crowd:
				var e: SimState.EnemyState = Waves.spawn_enemy(st)
				var a: float = PI * 2.0 * float(ring % 97) / 97.0
				var r: float = 8.0 + 3.0 * float(ring % 3)
				e.x = st.bal.base_x + cos(a) * r
				e.y = st.bal.base_y + sin(a) * r
				ring += 1
			st.events.clear()
		var t0 := Time.get_ticks_usec()
		if player == "idle":
			steer[0] = 0.0
			steer[1] = 0.0
		else:
			Autopilot.steer(st, steer)
		var t1 := Time.get_ticks_usec()
		st.t += dt
		Waves.update_waves(st, dt)
		var t2 := Time.get_ticks_usec()
		PlayerSim.update_player(st, dt, steer[0], steer[1])
		var t3 := Time.get_ticks_usec()
		Enemies.update_enemies(st, dt)
		var t4 := Time.get_ticks_usec()
		Towers.update_buildings(st, dt)
		var t5 := Time.get_ticks_usec()
		Projectiles.update_shots(st, dt)
		var t6 := Time.get_ticks_usec()
		Drops.update_drops(st, dt)
		var t7 := Time.get_ticks_usec()
		Helpers.update_helpers(st, dt)
		var t8 := Time.get_ticks_usec()
		if player == "naive":
			_economy_naive(st)
		elif player == "autopilot":
			Autopilot.economy(st)
		# all three take the left card when a hand opens: that is the sheet's own auto-pick,
		# so a player who never thinks about cards still gets past the offer
		Autopilot.resolve_offer(st)
		st.events.clear()
		var t9 := Time.get_ticks_usec()
		if t8 - t1 > 2500:
			var parts := {"waves": t2 - t1, "player": t3 - t2, "enemies": t4 - t3, "towers": t5 - t4, "shots": t6 - t5, "drops": t7 - t6, "helpers": t8 - t7}
			var worst := ""
			var wv := -1
			for k in parts:
				if parts[k] > wv:
					wv = parts[k]
					worst = k
			slow.append("step %d wave %d: %d us, worst %s %d us, enemies %d (was %d), drops %d, spawn_left %d" % [n, st.wave, t8 - t1, worst, wv, st.enemies.size(), prev_enemies, st.drops.size(), st.spawn_left])
		cols["autopilot"].append((t1 - t0) + (t9 - t8))
		cols["waves"].append(t2 - t1)
		cols["player"].append(t3 - t2)
		cols["enemies"].append(t4 - t3)
		cols["towers"].append(t5 - t4)
		cols["shots"].append(t6 - t5)
		cols["drops"].append(t7 - t6)
		cols["helpers"].append(t8 - t7)
		total.append(t8 - t1)
		peak["enemies"] = maxi(peak["enemies"], st.enemies.size())
		peak["shots"] = maxi(peak["shots"], st.shots.size())
		peak["drops"] = maxi(peak["drops"], st.drops.size())
		peak["helpers"] = maxi(peak["helpers"], st.helpers.size())
		peak["buildings"] = maxi(peak["buildings"], st.buildings.size())
		prev_enemies = st.enemies.size()
		ran += 1
	print("sim_profile: threat %d" % threat)
	print("sim_profile: seed %d, %d steps, final wave %d, outcome %s" % [seed_value, ran, st.wave, st.outcome])
	print("sim_profile: player %s, seed %d, wave %d, cleared %d, outcome %s, t %.0f s, cards %d, towers %d" % [
		player, seed_value, st.wave, st.wave_logged, st.outcome, st.t, st.stats.cards_taken, st.buildings.size()])
	print("sim_profile: state hash %d, ids %d, base hp %.3f" % [Sim._world_hash(st), st.next_id_counter, st.base_hp])
	print("sim_profile: peaks %s" % JSON.stringify(peak))
	print("%-10s %9s %9s %9s %10s" % ["system", "avg us", "p99 us", "max us", "share"])
	var sum_avg := 0.0
	for s in SYSTEMS:
		if s != "autopilot":
			sum_avg += _avg(cols[s])
	for s in SYSTEMS:
		var c: PackedFloat64Array = cols[s]
		var share := "" if s == "autopilot" else "%.1f%%" % (100.0 * _avg(c) / sum_avg)
		print("%-10s %9.1f %9.1f %9.1f %10s" % [s, _avg(c), _pct(c, 0.99), _max(c), share])
	print("%-10s %9.1f %9.1f %9.1f   (sim only, budget %.0f us)" % ["STEP", _avg(total), _pct(total, 0.99), _max(total), BUDGET_US])
	var over_budget := 0
	for v in total:
		if v > BUDGET_US:
			over_budget += 1
	print("sim_profile: %d of %d steps over %.0f us; %d steps over 2500 us" % [over_budget, ran, BUDGET_US, slow.size()])
	for line in slow.slice(0, 25):
		print("slow: " + line)
	quit(0)


func _avg(a: PackedFloat64Array) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(1.0, float(a.size()))


func _max(a: PackedFloat64Array) -> float:
	var m := 0.0
	for v in a:
		m = maxf(m, v)
	return m


func _pct(a: PackedFloat64Array, p: float) -> float:
	var b := a.duplicate()
	b.sort()
	return b[int(float(b.size() - 1) * p)] if b.size() > 0 else 0.0


## The naive player's economy: coins off the ground and off the tables, then the cheapest plot
## it can pay for, and nothing else. No tools, no repair, no reroll. It is `SimAutopilot.economy`
## with the two decisions a player who does not think about the run never makes, kept here so
## the measurement harness can ask the question without a mode flag in shipped code.
func _economy_naive(st: SimState) -> void:
	var p: SimState.PlayerState = st.player
	for c in st.drops:
		if c.z <= 0.0 and not c.taken:
			c.taken = true
			p.coins += c.worth
			st.stats.add_earned("ground", c.worth)
	for b in st.buildings:
		if b.table > 0.0:
			p.coins += b.table
			st.stats.add_earned("table", b.table)
			b.table = 0.0
	for n in range(5):
		var best_pad: SimState.PadState = null
		var best_left: float = INF
		for pad in st.pads:
			if not pad.active or pad.done or pad.cool > 0.0 or pad.kind == &"repair":
				continue
			var left: float = pad.cost - pad.paid
			if left <= p.coins and left < best_left:
				best_left = left
				best_pad = pad
		if best_pad == null:
			break
		p.coins -= best_left
		st.stats.add_spent(String(best_pad.kind), best_left)
		best_pad.paid = best_pad.cost
		PlayerSim.complete_pad(st, best_pad)
