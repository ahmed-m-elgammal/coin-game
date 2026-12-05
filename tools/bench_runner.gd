extends SceneTree
## Headless bench: N scripted runs of the simulation, counters out as JSON (port plan 1.4).
##
##   godot --headless --path . --script tools/bench_runner.gd -- \
##       --runs 3 --steps 36000 --threat 0 --run threat --seed 20260101 --deck "" --out bench-out
##
## One run is one seeded simulation played by SimAutopilot for `steps` ticks at a fixed dt,
## which is what the game does on a mid-range phone. The runner writes the counters on a
## whitelist, so a new counter has to be added here on purpose rather than leaking out.
##
## The run stops on its own terms (E4): the final boss dies, the castle falls, or the step
## budget runs out. `--run` picks the RunDef, so the bench can play any mode in data/runs.

const Autopilot = preload("res://sim/autopilot.gd")

const DT := 1.0 / 60.0
const OUT_DIR := "res://bench-out"

## Every key a run may write. Anything not named here stays in the simulation.
const WHITELIST := [
	"run", "seed", "threat_tier", "difficulty", "run_id", "deck", "steps", "ticks", "sim_time",
	"wave", "waves_logged", "over", "outcome", "base_hp", "base_max", "castle_level", "coins",
	"earned", "spent", "kills", "base_damage", "spawned", "spawned_kind", "bosses",
	"final_boss", "offers", "rerolls", "cards", "buildings", "helpers", "towers",
	"enemies_live", "drops_live", "replay_hash", "ms", "us_per_step",
]

var _args: Dictionary = {}


func _init() -> void:
	_parse(OS.get_cmdline_user_args())
	var runs: int = int(_args.get("runs", 1))
	var steps: int = int(_args.get("steps", 3600))
	var threat: int = int(_args.get("threat", 0))
	var seed0: int = int(_args.get("seed", 20260101))
	var seeds: Array = []
	var seeds_raw: String = String(_args.get("seeds", ""))
	if seeds_raw != "":
		for part in seeds_raw.split(","):
			if part.strip_edges() != "":
				seeds.append(int(part.strip_edges()))
	var deck: Array = []
	var deck_raw: String = String(_args.get("deck", ""))
	if deck_raw != "":
		for part in deck_raw.split(","):
			if part.strip_edges() != "":
				deck.append(StringName(part.strip_edges()))
	var difficulty: String = String(_args.get("difficulty", "normal"))
	var run_id: String = String(_args.get("run", "threat"))
	var out_dir: String = String(_args.get("out", OUT_DIR))
	var rows: Array = []
	for i in range(runs):
		var seed_i: int = int(seeds[i]) if i < seeds.size() else seed0 + i
		rows.append(_run(i, seed_i, threat, deck, steps, difficulty, run_id))
	var payload: Dictionary = {
		"generated_at": Time.get_datetime_string_from_system(true),
		"dt": DT, "runs": runs, "steps": steps, "threat_tier": threat, "seed": seed0, "seeds": seeds,
		"difficulty": difficulty, "run_id": run_id,
		"results": rows,
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var stamp: String = Time.get_datetime_string_from_system(false, true).replace("-", "").replace(":", "").replace("T", "-").replace(" ", "-")
	var path: String = "%s/%s.json" % [out_dir, stamp]
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("bench_runner: cannot write %s" % path)
		quit(1)
		return
	f.store_string(JSON.stringify(payload, "  "))
	f.close()
	for r in rows:
		print("bench_runner: run %d seed %d wave %d %s base_hp %.1f earned %.0f kills %s %.1f ms" % [
			r["run"], r["seed"], r["wave"], r["outcome"], r["base_hp"], _sum(r["earned"]), r["kills"], r["ms"]])
	print("bench_runner: wrote %s" % path)
	quit(0)


func _run(index: int, seed_value: int, threat: int, deck: Array, steps: int, difficulty: String = "normal", run_id: String = "threat") -> Dictionary:
	var st: SimState = Sim.create(seed_value, threat, deck, null, StringName(difficulty), StringName(run_id))
	var dir: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
	var t0: int = Time.get_ticks_usec()
	var ticks: int = 0
	for i in range(steps):
		# a card offer pauses the run; the autopilot takes the left card and play resumes
		Autopilot.resolve_offer(st)
		Autopilot.steer(st, dir)
		Sim.step(st, DT, dir[0], dir[1])
		Autopilot.economy(st)
		ticks = i + 1
		if st.over:
			break
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var row: Dictionary = {
		"run": index, "seed": seed_value, "threat_tier": threat,
		"difficulty": String(st.difficulty), "run_id": String(st.run_id),
		"deck": _names(deck), "steps": steps, "sim_time": st.t,
		"wave": st.wave, "waves_logged": st.stats.waves.size(), "over": st.over, "outcome": String(st.outcome),
		"base_hp": st.base_hp, "base_max": st.base_max, "castle_level": st.castle_level,
		"coins": st.player.coins,
		"earned": _clean(st.stats.earned), "spent": _clean(st.stats.spent),
		"kills": _clean(st.stats.kills), "base_damage": st.stats.base_damage,
		"spawned": st.stats.spawned, "spawned_kind": _clean(st.stats.spawned_kind),
		"bosses": st.stats.bosses, "final_boss": st.stats.final_boss,
		"offers": st.stats.offers, "rerolls": st.stats.rerolls, "cards": st.stats.cards_taken,
		"buildings": st.buildings.size(), "helpers": st.helpers.size(),
		"towers": _tower_count(st),
		"enemies_live": st.enemies.size(), "drops_live": st.drops.size(),
		"replay_hash": Sim.replay_hash(seed_value, threat, deck),
		"ms": snappedf(ms, 0.001), "us_per_step": snappedf(ms * 1000.0 / float(maxi(ticks, 1)), 0.001),
	}
	for k in row:
		if not WHITELIST.has(k):
			push_error("bench_runner: key %s is not on the whitelist" % k)
	return row


func _tower_count(st: SimState) -> int:
	var n: int = 0
	for b in st.buildings:
		if b.type != &"":
			n += 1
	return n


func _clean(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in d:
		out[String(k)] = d[k]
	return out


func _names(deck: Array) -> Array:
	var out: Array = []
	for d in deck:
		out.append(String(d))
	return out


func _sum(d: Dictionary) -> float:
	var s: float = 0.0
	for k in d:
		s += float(d[k])
	return s


func _parse(argv: PackedStringArray) -> void:
	var i: int = 0
	while i < argv.size():
		var a: String = argv[i]
		if a.begins_with("--"):
			var key: String = a.substr(2)
			if i + 1 < argv.size() and not argv[i + 1].begins_with("--"):
				_args[key] = argv[i + 1]
				i += 1
			else:
				_args[key] = true
		i += 1
