extends SceneTree
## Where the simulation step's time goes, by system, over one fixed seeded run.
##
##   godot --headless --path . --script tools/sim_profile.gd -- --seed 2026 --steps 72000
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
	for i in range(args.size() - 1):
		if args[i] == "--seed":
			seed_value = int(args[i + 1])
		if args[i] == "--steps":
			steps = int(args[i + 1])
	var st: SimState = Sim.create(seed_value)
	var dt: float = Sim.step_dt(st)
	var steer := PackedFloat64Array([0.0, 0.0])
	var cols := {}
	for s in SYSTEMS:
		cols[s] = PackedFloat64Array()
	var total := PackedFloat64Array()
	var peak := {"enemies": 0, "shots": 0, "drops": 0, "helpers": 0, "buildings": 0}
	var ran := 0
	var wave_peak := {}
	for n in range(steps):
		if st.over:
			break
		var t0 := Time.get_ticks_usec()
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
		Autopilot.economy(st)
		Autopilot.resolve_offer(st)
		st.events.clear()
		var t9 := Time.get_ticks_usec()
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
		ran += 1
	print("sim_profile: seed %d, %d steps, final wave %d, outcome %s" % [seed_value, ran, st.wave, st.outcome])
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
