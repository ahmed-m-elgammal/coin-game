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
##
## `--case <id|path>` runs one case out of `tests/bench/cases/` instead: its deck at each of its
## levels and every seed, with the reference run beside it (see `_run_case`).
##
## `--check-cases` reads every case in `tests/bench/cases/` and exits non-zero when one cannot
## say what it measured: a case that names no card, tool or `name`, or that runs one level
## without stating a `single_level` reason, is refused rather than printed green.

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
	"hero", "hero_level", "levels", "tools", "pi",
]

var _args: Dictionary = {}
## A boss mechanic a case puts on the final boss of its own runs ("boss_mechanic"), so a mechanic
## can be benched without a tier file that states it. The reference runs never carry it.
var _boss_mechanic: Mechanic = null


func _init() -> void:
	_parse(OS.get_cmdline_user_args())
	if _args.has("check-cases"):
		quit(_check_cases())
		return
	if _args.has("case"):
		quit(_run_case(String(_args["case"])))
		return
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
	var path: String = _write(payload, out_dir)
	if path == "":
		quit(1)
		return
	for r in rows:
		print("bench_runner: run %d seed %d wave %d %s base_hp %.1f earned %.0f kills %s %.1f ms" % [
			r["run"], r["seed"], r["wave"], r["outcome"], r["base_hp"], _sum(r["earned"]), r["kills"], r["ms"]])
	print("bench_runner: wrote %s" % path)
	quit(0)


## One case from `tests/bench/cases`: the case's deck at each of its levels, every seed, and the
## reference run beside it, which is the same seeds and threat with no deck. A case is content's
## own evidence, so what it is judged on is the medians this prints, never a hand sum.
##
##   godot --headless --path . --script tools/bench_runner.gd -- --case apprentice
##   godot --headless --path . --script tools/bench_runner.gd -- --case tests/bench/cases/apprentice.json
##
## A case may name `hero` and `hero_level` (the per-hero fit), `tools` (the only tool ids the run
## may buy, so one tool's price band is read on its own), `reference_deck` (what to compare
## against, empty by default), `within` (how many waves the medians may differ, 2 by default, which
## is the number every card case states in its own `assert` line), `steps`, and `level_deck`
## (true: every deck card and the hero are at the level, instead of just the case's own card).
##
## Exit: 0 every checkable assertion passed, 1 one failed, 2 the case could not run.
func _run_case(path_or_id: String) -> int:
	var case_path: String = path_or_id
	if not case_path.begins_with("res://") and not case_path.begins_with("/"):
		case_path = "res://tests/bench/cases/%s.json" % path_or_id
	var file: FileAccess = FileAccess.open(case_path, FileAccess.READ)
	if file == null:
		push_error("bench_runner: cannot open the case %s" % case_path)
		return 2
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("bench_runner: %s is not a case object" % case_path)
		return 2
	var case: Dictionary = parsed
	var card: String = String(case.get("card", ""))
	var deck: Array = case.get("deck", [])
	var levels: Array = case.get("levels", [1])
	var seeds: Array = case.get("seeds", [1])
	var threat: int = int(case.get("threat", 0))
	var steps: int = int(case.get("steps", 200000))
	var difficulty: String = String(case.get("difficulty", "normal"))
	var run_id: String = String(case.get("run", "threat"))
	var hero_id: StringName = StringName(String(case.get("hero", "")))
	var hero_level: int = int(case.get("hero_level", 1))
	var tool_ids: Array = []
	for t in case.get("tools", []):
		tool_ids.append(StringName(String(t)))
	var reference_deck: Array = case.get("reference_deck", [])
	var within: int = int(case.get("within", 2))
	var level_deck: bool = bool(case.get("level_deck", false))
	# A case says what it measured: its card, else the tools it holds, else its own `name`. A
	# green line that reads "case  level 1: PASS" tells a reader nothing, so a case that names
	# none of the three is refused here rather than run (main, 5 December 2026).
	var case_name: String = _case_name(card, tool_ids, case)
	if case_name == "":
		push_error("bench_runner: %s names no card, no tools and no name" % case_path)
		print("bench_runner: case %s: cannot run, the case names nothing it measured" % case_path.get_file())
		return 2
	# A case that runs one level never compares anything, so a PASS from it is a green line about
	# one number. That is right for a tool's price band and for a mechanic and wrong for a card,
	# and the case has to say which it is instead of the runner guessing.
	if levels.size() < 2 and String(case.get("single_level", "")).strip_edges() == "":
		push_error("bench_runner: %s runs one level and states no single_level reason" % case_path)
		print("bench_runner: case %s: cannot run, one level and no single_level reason" % case_name)
		return 2
	# "balance": numbers the case sets on the deck's runs only, so the reference beside it is the
	# shipped Balance and the delta is that number's own effect (agents.md 2.2, step 5)
	var override_bal: Balance = null
	var overrides: Dictionary = case.get("balance", {})
	if not overrides.is_empty():
		override_bal = Sim.balance().duplicate()
		for key in overrides:
			if not (key in override_bal):
				push_error("bench_runner: case %s sets balance.%s, which Balance does not have" % [case_path, key])
				return 2
			override_bal.set(key, float(overrides[key]))

	# A case names the tier it is judged at, and a tier with no ThreatDef cannot be played: the
	# bench says so rather than quietly running the fallback the simulation logs and then uses.
	var catalog: DataRegistry = Sim.catalog()
	if catalog == null or not catalog.threats.has(threat):
		push_error("bench_runner: case %s names threat tier %d, which has no ThreatDef in data/threats" % [case_path, threat])
		print("bench_runner: case %s: cannot run, no ThreatDef for tier %d" % [case_name, threat])
		return 2

	var mech_spec: Dictionary = case.get("boss_mechanic", {})
	var case_mechanic: Mechanic = null
	if not mech_spec.is_empty():
		case_mechanic = _mechanic_from(mech_spec)
		if case_mechanic == null:
			push_error("bench_runner: case %s states a boss_mechanic the bench cannot build" % case_path)
			return 2

	var reference: Array = []
	for s in seeds:
		reference.append(_run(0, int(s), threat, reference_deck, steps, difficulty, run_id, {}, hero_id, hero_level))
	var reference_waves: int = _median_waves(reference)
	# How much castle health a seed may end below its reference and still count as the same run.
	# A tenth of the castle by default, stated per case by `within_hp` when a card is expected to
	# trade health for something else.
	var hp_margin: float = 0.0
	if not reference.is_empty():
		hp_margin = float(case.get("within_hp", 0.10)) * float(reference[0].get("base_max", 100.0))
	# How many waves a seed may end below its reference where both sides lost. Two, the width the
	# old median tolerance used, so a card that costs a seed two waves is a regression and not a tie.
	var wave_floor: int = int(case.get("within_waves", 2))

	var rows: Array = []
	var checks: Array = []
	var all_pass: bool = true
	for level in levels:
		var level_map: Dictionary = {}
		if card != "":
			level_map[StringName(card)] = int(level)
		# "level_deck": every card of the deck at the level, and the hero too, which is how a
		# whole loadout is measured against the power index (meta slice 4)
		var level_hero: int = hero_level
		if level_deck:
			for id in deck:
				level_map[StringName(String(id))] = int(level)
			level_hero = int(level)
		var runs: Array = []
		_boss_mechanic = case_mechanic
		for s in seeds:
			runs.append(_run(0, int(s), threat, deck, steps, difficulty, run_id, level_map, hero_id, level_hero, override_bal, tool_ids))
		_boss_mechanic = null
		var waves: int = _median_waves(runs)
		var level_rows: Array = []
		var level_pass: bool = true
		for i in range(runs.size()):
			var mine: Dictionary = runs[i]
			var theirs: Dictionary = reference[i] if i < reference.size() else {}
			var judged: Dictionary = _judge_seed(mine, theirs, hp_margin, wave_floor)
			level_rows.append(judged)
			level_pass = level_pass and bool(judged["pass"])
			print("bench_runner: case %s level %d seed %d: %d waves castle %.0f | reference %d waves castle %.0f: %s on %s" % [
				case_name, int(level), int(judged["seed"]), int(judged["case_wave"]), float(judged["case_hp"]),
				int(judged["reference_wave"]), float(judged["reference_hp"]),
				"ok" if bool(judged["pass"]) else "OUT", String(judged["judged_on"])])
		var failed: int = 0
		for j in level_rows:
			if not bool(j["pass"]):
				failed += 1
		all_pass = all_pass and level_pass
		rows.append({
			"level": int(level), "waves_median": waves, "reference_waves_median": reference_waves,
			"seeds": level_rows, "seeds_failed": failed, "within_hp": hp_margin, "within_waves": wave_floor,
			"runs": runs,
		})
		checks.append({"check": "every seed holds its side of the comparison", "level": int(level), "value": failed, "pass": level_pass})
		print("bench_runner: case %s level %d: median %d waves cleared, reference %d; %d of %d seeds out" % [
			case_name, int(level), waves, reference_waves, failed, level_rows.size()])

	# A case may also hold a run to a share of its income. The bible caps all tool spend at 8% of
	# what the run earned, and every tool's own price inside a 3.5%-7% band (ARCHITECTURE 5.9);
	# the bench is the only place either number comes off a real run, so the case states it and
	# the runner reads it off every run of the case.
	var share: Dictionary = case.get("share", {})
	var share_row: Dictionary = {}
	if not share.is_empty():
		var field: String = String(share.get("field", "tool"))
		var max_share: float = float(share.get("max", 0.08))
		var min_share: float = float(share.get("min", 0.0))
		var worst: float = 0.0
		var lowest: float = INF
		for r in rows:
			for run in r["runs"]:
				var income: float = _sum(run["earned"])
				var spent_field: float = float((run["spent"] as Dictionary).get(field, 0.0))
				var frac: float = spent_field / income if income > 0.0 else 0.0
				worst = maxf(worst, frac)
				lowest = minf(lowest, frac)
		if lowest == INF:
			lowest = 0.0
		var ok_max: bool = worst <= max_share
		all_pass = all_pass and ok_max
		checks.append({"check": "%s spend at most %.2f%% of run income" % [field, max_share * 100.0], "value": snappedf(worst * 100.0, 0.001), "pass": ok_max})
		print("bench_runner: case %s: %s spend %.3f%% of income at worst (cap %.2f%%), %.3f%% at least, %s" % [
			case_name, field, worst * 100.0, max_share * 100.0, lowest * 100.0, "ok" if ok_max else "OVER"])
		if min_share > 0.0:
			var ok_min: bool = lowest >= min_share
			all_pass = all_pass and ok_min
			checks.append({"check": "%s spend at least %.2f%% of run income" % [field, min_share * 100.0], "value": snappedf(lowest * 100.0, 0.001), "pass": ok_min})
			print("bench_runner: case %s: %s spend %.3f%% of income at least (floor %.2f%%), %s" % [
				case_name, field, lowest * 100.0, min_share * 100.0, "ok" if ok_min else "UNDER"])
		share_row = {"field": field, "max": max_share, "min": min_share, "worst": snappedf(worst, 0.000001), "lowest": snappedf(lowest, 0.000001)}

	var payload: Dictionary = {
		"generated_at": Time.get_datetime_string_from_system(true),
		"case": case_path, "name": case_name, "card": card, "deck": _names(deck), "reference_deck": _names(reference_deck),
		"levels": levels, "seeds": seeds, "threat_tier": threat, "difficulty": difficulty,
		"run_id": run_id, "hero": String(hero_id), "hero_level": hero_level, "tools": _names(tool_ids),
		"checks": checks, "pass": all_pass, "rows": rows, "share": share_row, "within": within,
	}
	var path: String = _write(payload, String(_args.get("out", OUT_DIR)))
	print("bench_runner: case %s: %s" % [case_name, "PASS" if all_pass else "FAIL"])
	print("bench_runner: wrote %s" % path)
	return 0 if all_pass else 1


## What a case calls itself in its own output: its card, else the tools it holds, else the
## `name` it states. Empty when it states none of the three, which is a case the runner refuses.
static func _case_name(card: String, tool_ids: Array, case: Dictionary) -> String:
	if card != "":
		return card
	if not tool_ids.is_empty():
		var parts: Array = []
		for t in tool_ids:
			parts.append(String(t))
		return "+".join(parts)
	return String(case.get("name", "")).strip_edges()


## Reads every case and refuses the ones that cannot say what they measured. This is the check
## the sweep runs first: a case that would print green without naming itself, or without a
## second level, fails here instead of in a table somebody is trusting.
func _check_cases() -> int:
	var dir: DirAccess = DirAccess.open("res://tests/bench/cases")
	if dir == null:
		push_error("bench_runner: cannot open res://tests/bench/cases")
		return 2
	var problems: int = 0
	var seen: int = 0
	var names: Dictionary = {}
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		seen += 1
		var path: String = "res://tests/bench/cases/%s" % f
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			print("bench_runner: %s: cannot open" % f)
			problems += 1
			continue
		var parsed = JSON.parse_string(file.get_as_text())
		file.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			print("bench_runner: %s: not a case object" % f)
			problems += 1
			continue
		var case: Dictionary = parsed
		var card: String = String(case.get("card", ""))
		var tool_ids: Array = []
		for t in case.get("tools", []):
			tool_ids.append(StringName(String(t)))
		var case_name: String = _case_name(card, tool_ids, case)
		if case_name == "":
			print("bench_runner: %s: names no card, no tools and no name" % f)
			problems += 1
			continue
		if names.has(case_name):
			print("bench_runner: %s: calls itself %s, and %s already does" % [f, case_name, names[case_name]])
			problems += 1
		names[case_name] = f
		var levels: Array = case.get("levels", [1])
		if levels.size() < 2 and String(case.get("single_level", "")).strip_edges() == "":
			print("bench_runner: %s: runs one level and states no single_level reason" % f)
			problems += 1
		if levels.size() < 2 and String(case.get("single_level", "")).strip_edges() != "":
			print("bench_runner: %s: %s, one level (%s)" % [f, case_name, String(case.get("single_level", ""))])
	print("bench_runner: %d cases, %d problems" % [seen, problems])
	return 0 if problems == 0 else 1


## One seed's case run against the reference run of the same seed. The two are only comparable
## where they measured the same thing: on a seed where both sides reached the same wave, the number
## to compare is the castle health they ended on, and on a seed where the waves differ the only
## honest comparison is won against lost. A median hides both of those, because half the runs on
## either side of the cliff land on a number no single run reached.
func _judge_seed(mine: Dictionary, theirs: Dictionary, margin: float, floor_waves: int) -> Dictionary:
	var my_wave: int = int(mine.get("waves_logged", 0))
	var ref_wave: int = int(theirs.get("waves_logged", 0))
	var my_hp: float = float(mine.get("base_hp", 0.0))
	var ref_hp: float = float(theirs.get("base_hp", 0.0))
	var same: bool = my_wave == ref_wave
	var ok: bool = false
	var on: String = "castle health"
	if same:
		ok = my_hp >= ref_hp - margin
	else:
		on = "won or lost"
		ok = my_hp > 0.0 or (ref_hp <= 0.0 and my_wave >= ref_wave - floor_waves)
	return {
		"seed": int(mine.get("seed", 0)), "case_wave": my_wave, "case_hp": snappedf(my_hp, 0.1),
		"reference_wave": ref_wave, "reference_hp": snappedf(ref_hp, 0.1),
		"judged_on": on, "pass": ok,
	}


## The median waves a set of runs logged. Even counts take the lower middle rounded towards it,
## so a case's number is a wave a run actually reached and not a fraction of two.
func _median_waves(runs: Array) -> int:
	var waves: Array = []
	for r in runs:
		waves.append(int(r["waves_logged"]))
	waves.sort()
	if waves.is_empty():
		return 0
	return int(waves[(waves.size() - 1) / 2])


## One JSON file per invocation, stamped to the second, in the bench-out directory.
func _write(payload: Dictionary, out_dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var stamp: String = Time.get_datetime_string_from_system(false, true).replace("-", "").replace(":", "").replace("T", "-").replace(" ", "-")
	var path: String = "%s/%s.json" % [out_dir, stamp]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("bench_runner: cannot write %s" % path)
		return ""
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
	return path


## A Mechanic out of a case's JSON: {"kind": "phases", "value": 0, "phases": [{"at": 0.6,
## "speed_mult": 1.2, "mechanics": [{"kind": "raise", ...}]}]}. Null for a kind it does not know.
func _mechanic_from(spec: Dictionary) -> Mechanic:
	var m := Mechanic.new()
	var kind: String = String(spec.get("kind", "")).to_upper()
	if not Mechanic.Kind.has(kind):
		return null
	m.kind = Mechanic.Kind[kind]
	for key in ["value", "value2", "interval", "duration", "radius"]:
		m.set(key, float(spec.get(key, 0.0)))
	for row in spec.get("phases", []):
		var ph := Phase.new()
		ph.at = float(row.get("at", 1.0))
		ph.speed_mult = float(row.get("speed_mult", 1.0))
		ph.damage_mult = float(row.get("damage_mult", 1.0))
		for sub in row.get("mechanics", []):
			var pm: Mechanic = _mechanic_from(sub)
			if pm == null:
				return null
			ph.mechanics.append(pm)
		m.phases.append(ph)
	return m


func _run(index: int, seed_value: int, threat: int, deck: Array, steps: int, difficulty: String = "normal", run_id: String = "threat", levels: Dictionary = {}, hero_id: StringName = &"", hero_level: int = 1, bal: Balance = null, tools: Array = []) -> Dictionary:
	var st: SimState = Sim.create(seed_value, threat, deck, bal, StringName(difficulty), StringName(run_id), null, levels, hero_id, hero_level, tools)
	if _boss_mechanic != null:
		var heavy: BossDef = (st.boss_def.duplicate() as BossDef) if st.boss_def != null else BossDef.new()
		heavy.mechanic = _boss_mechanic
		st.boss_def = heavy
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
		"hero": String(hero_id), "hero_level": hero_level, "levels": _clean(levels),
		"tools": _names(tools), "pi": snappedf(st.pi, 0.0001),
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
