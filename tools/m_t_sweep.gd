extends SceneTree
## Where does the autopilot lose? Plays one tier at a series of `m_t` values and prints the
## clear rate and the castle at the end for each (docs/THREATS.md).
##
##   godot --headless --path . --script tools/m_t_sweep.gd -- \
##       --tier 10 --seeds 3 --values 2.33,3,4,5,6 --steps 48000
##
## A clear is `outcome == win` with the castle alive. The deck is the bible's starting set, the
## same one docs/THREATS.md measures with. `m_t` is overwritten after `Sim.create`, so the data
## on disk is not touched and the tier's own modifiers still apply on top.

const Autopilot = preload("res://sim/autopilot.gd")
const DT := 1.0 / 60.0
const STARTER := [&"sharpArrows", &"tautString", &"blackPowder", &"temperedBlade", &"magnet",
	&"reinforcedWalls", &"discount", &"batHunter"]


func _init() -> void:
	var args: Dictionary = {}
	var raw: PackedStringArray = OS.get_cmdline_user_args()
	var i := 0
	while i < raw.size():
		if raw[i].begins_with("--") and i + 1 < raw.size():
			args[raw[i].substr(2)] = raw[i + 1]
			i += 2
		else:
			i += 1
	var tier: int = int(args.get("tier", 10))
	var seeds: int = int(args.get("seeds", 3))
	var steps: int = int(args.get("steps", 48000))
	var seed0: int = int(args.get("seed", 20260101))
	var values: Array = []
	for part in String(args.get("values", "2.33,3,4,5")).split(","):
		if part.strip_edges() != "":
			values.append(float(part))
	print("m_t sweep: tier %d, %d seeds from %d, %d steps, starter deck" % [tier, seeds, seed0, steps])
	for v in values:
		var wins := 0
		var hp_sum := 0.0
		var wave_sum := 0
		for s in range(seeds):
			var st: SimState = Sim.create(seed0 + s, tier, STARTER)
			st.m_t = float(v)
			var dir: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
			for _t in range(steps):
				Autopilot.resolve_offer(st)
				Autopilot.steer(st, dir)
				Sim.step(st, DT, dir[0], dir[1])
				Autopilot.economy(st)
				if st.over:
					break
			if st.outcome == &"win" and st.base_hp > 0.0:
				wins += 1
			hp_sum += st.base_hp
			wave_sum += st.wave
		print("  m_t %.2f: clear %d/%d, castle %.1f, mean wave %.1f" % [v, wins, seeds, hp_sum / seeds, float(wave_sum) / seeds])
	quit(0)
