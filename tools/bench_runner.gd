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
	"earned", "spent", "kills", "base_damage", "spawned", "spawned_kind", "bosses", "arrows", "boss_damage", "boss_damage_src", "cleave_multi",
	"frozen", "barricade_blocks", "keg_damage", "peons_raised", "swings_stopped",
	"upgrades_bought", "nonlethal_damage", "nonlethal_hits", "first_hit_damage", "first_hit_count", "wave_stats",
	"final_boss", "offers", "rerolls", "cards", "buildings", "helpers", "towers",
	"enemies_live", "drops_live", "replay_hash", "ms", "us_per_step",
	"hero", "hero_level", "levels", "tools", "pi",
]

var _args: Dictionary = {}
## A boss mechanic a case puts on the final boss of its own runs ("boss_mechanic"), so a mechanic
## can be benched without a tier file that states it. The reference runs never carry it.
var _boss_mechanic: Mechanic = null
## Set from the case's `press` line by `_run_case`: when it is "useful" the bench player presses
## a tool only at a moment the press would land (`Tools.would_land`), which is what a case that
## measures an effect needs. Both sides of the case get the same player, so the only thing that
## differs between them is the tool (T10.2).
var _tools_useful: bool = false
## The tools a run must not buy: a tool case's reference is the same run with the tool in the row
## and not a charge to buy, so it is the run with the tool not bought and nothing else moved.
var _unbuy: Array = []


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
	# A case that measures a tool's effect asks for the player that presses when the press would
	# land, and for a reference that is this same run with the tool unbought: the deck, the seeds
	# and the player are the same on both sides, so the counter difference is the tool's.
	_tools_useful = String(case.get("press", "")) == "useful"
	_unbuy = tool_ids.duplicate()
	for s in seeds:
		reference.append(_run(0, int(s), threat, reference_deck, steps, difficulty, run_id, {}, hero_id, hero_level, null, tool_ids))
	_unbuy = []
	var reference_waves: int = _median_waves(reference)
	# How much of the castle a seed may end below its reference and still count as the same run,
	# as a share and never as a number of points: a card may change the castle's own maximum, and
	# 40 of 40 is a full castle while 52.8 of 80 is two thirds of one, so raw health reads the
	# first as a 13 point regression. A tenth by default, looser per case by `within_hp` when a
	# card states a cost of its own.
	var within_hp: float = float(case.get("within_hp", 0.10))
	# What the castle half of a seed is judged on. "share" is the castle that survived, which is
	# right for a card that costs nothing to play; "damage_taken" is what the castle was hit for,
	# which is right for a card whose stated cost is castle health (T8.3, bloodPact).
	var castle_on: String = String(case.get("castle_on", "share"))
	# How many waves a seed may end below its reference where both sides lost. Two, the width the
	# old median tolerance used, so a card that costs a seed two waves is a regression and not a tie.
	var wave_floor: int = int(case.get("within_waves", 2))
	# A card whose effect the wave and health numbers cannot see gets a `measure` block: a run
	# statistic the card moves, read on both sides, with the share it has to move it by. The
	# reference beside it is the same seeds with no deck, so the reference is what the run looks
	# like when the effect is absent, and a ratio of 1.00 there is the fixture proving it can tell.
	#
	# A block reads per wave by default. `per_field` names a second statistic to divide by instead,
	# which is how an average is read: damage per hit, or what one upgrade cost. A total cannot
	# show a card that makes every hit harder, because a wave's enemies die either way and the
	# damage a wave takes stops rising at the health they brought (T8.3).
	#
	# A case may state one `measure` or a list of `measures`, one per claim it makes.
	var measures: Array = []
	if case.has("measures"):
		measures = case.get("measures", [])
	elif case.has("measure"):
		measures = [case.get("measure")]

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
			var judged: Dictionary = _judge_seed(mine, theirs, within_hp, wave_floor, castle_on)
			level_rows.append(judged)
			level_pass = level_pass and bool(judged["pass"])
			print("bench_runner: case %s level %d seed %d: %d waves, castle %.0f of %.0f (%.0f%%) | reference %d waves, castle %.0f of %.0f (%.0f%%): %s on %s" % [
				case_name, int(level), int(judged["seed"]), int(judged["case_wave"]), float(judged["case_hp"]), float(judged["case_max"]), float(judged["case_share"]) * 100.0,
				int(judged["reference_wave"]), float(judged["reference_hp"]), float(judged["reference_max"]), float(judged["reference_share"]) * 100.0,
				"ok" if bool(judged["pass"]) else "OUT", String(judged["judged_on"])])
			if String(judged["judged_on"]) == "castle damage taken":
				print("bench_runner: case %s level %d seed %d: castle took %.1f with the card, %.1f without, over the %d waves both played (needs at most %.2fx)" % [
					case_name, int(level), int(judged["seed"]), float(judged["case_damage"]), float(judged["reference_damage"]), mini(int(judged["case_wave"]), int(judged["reference_wave"])), 1.0 + within_hp])
		var failed: int = 0
		for j in level_rows:
			if not bool(j["pass"]):
				failed += 1
		all_pass = all_pass and level_pass
		rows.append({
			"level": int(level), "waves_median": waves, "reference_waves_median": reference_waves,
			"seeds": level_rows, "seeds_failed": failed, "within_hp": within_hp, "within_waves": wave_floor,
			"runs": runs,
		})
		checks.append({"check": "every seed holds its side of the comparison", "level": int(level), "value": failed, "pass": level_pass})
		print("bench_runner: case %s level %d: median %d waves cleared, reference %d; %d of %d seeds out" % [
			case_name, int(level), waves, reference_waves, failed, level_rows.size()])
		for m_block in measures:
			if typeof(m_block) != TYPE_DICTIONARY:
				continue
			var measure: Dictionary = m_block
			var m_field: String = String(measure.get("field", "kills"))
			var m_per: String = String(measure.get("per_field", ""))
			var m_min: float = float(measure.get("min_ratio", 0.0))
			# A card that states a different share at each level gets a floor per level rather than
			# one round figure under both of them (T8.3: goldFever pays 25% at level 1, 40% at 7).
			var m_by_level: Dictionary = measure.get("min_ratio_by_level", {})
			if m_by_level.has(str(int(level))):
				m_min = float(m_by_level[str(int(level))])
			var m_value: float = float(measure.get("min_value", 0.0))
			var m_max: float = float(measure.get("max_ratio", 0.0))
			var matched: bool = bool(measure.get("matched", false))
			var unit: String = ("per %s" % m_per) if m_per != "" else "per wave"
			var from_w: int = int(measure.get("from_wave", 1))
			var to_w: int = int(measure.get("to_wave", 0))
			if matched:
				unit += (" (wave %d only)" % to_w if to_w > 0 and from_w == to_w else " (waves %d to %d)" % [from_w, to_w] if to_w > 0 else " (waves both sides played)")
			var case_rate: float = 0.0
			var ref_rate: float = 0.0
			if matched:
				var pair: Array = _matched(runs, reference, m_field, m_per, int(measure.get("from_wave", 1)), int(measure.get("to_wave", 0)))
				case_rate = float(pair[0])
				ref_rate = float(pair[1])
			else:
				case_rate = _rate(runs, m_field, m_per)
				ref_rate = _rate(reference, m_field, m_per)
			var ratio: float = case_rate / ref_rate if ref_rate > 0.0 else 0.0
			var m_ok: bool = case_rate >= m_value and (m_min <= 0.0 or ratio >= m_min - 1e-6) and (m_max <= 0.0 or ratio <= m_max + 1e-6)
			all_pass = all_pass and m_ok
			checks.append({"check": "%s %s at level %d is %.2f of the reference" % [m_field, unit, int(level), ratio], "value": snappedf(ratio, 0.001), "level": int(level), "pass": m_ok})
			print("bench_runner: case %s level %d: %s %s %.3f with the card, %.3f without (%.2fx, needs %s%s%s), %s" % [
				case_name, int(level), m_field, unit, case_rate, ref_rate, ratio,
				("%.2fx " % m_min if m_min > 0.0 else ""), ("at least %.3f" % m_value if m_value > 0.0 else ""),
				(" and at most %.2fx" % m_max if m_max > 0.0 else ""), "ok" if m_ok else "OUT"])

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
func _judge_seed(mine: Dictionary, theirs: Dictionary, within_hp: float, floor_waves: int, castle_on: String = "share") -> Dictionary:
	var my_wave: int = int(mine.get("waves_logged", 0))
	var ref_wave: int = int(theirs.get("waves_logged", 0))
	var my_hp: float = float(mine.get("base_hp", 0.0))
	var ref_hp: float = float(theirs.get("base_hp", 0.0))
	var my_max: float = maxf(float(mine.get("base_max", 1.0)), 1.0)
	var ref_max: float = maxf(float(theirs.get("base_max", 1.0)), 1.0)
	var my_share: float = my_hp / my_max
	var ref_share: float = ref_hp / ref_max
	var my_dmg: float = _matched_sum(mine, theirs, "base_damage")
	var ref_dmg: float = _matched_sum(theirs, mine, "base_damage")
	var same: bool = my_wave == ref_wave
	var ok: bool = false
	var on: String = "castle share"
	if castle_on == "damage_taken":
		# A card whose cost is castle health pays it up front, so the share that survived reads its
		# own price and not what it bought: what it bought is the damage the castle did not take.
		on = "castle damage taken"
		ok = my_dmg <= ref_dmg * (1.0 + within_hp)
	elif same:
		ok = my_share >= ref_share - within_hp
	else:
		on = "won or lost"
		ok = my_hp > 0.0 or (ref_hp <= 0.0 and my_wave >= ref_wave - floor_waves)
	return {
		"seed": int(mine.get("seed", 0)), "case_wave": my_wave, "case_hp": snappedf(my_hp, 0.1), "case_max": snappedf(my_max, 0.1),
		"case_share": snappedf(my_share, 0.001),
		"reference_wave": ref_wave, "reference_hp": snappedf(ref_hp, 0.1), "reference_max": snappedf(ref_max, 0.1),
		"reference_share": snappedf(ref_share, 0.001),
		"judged_on": on, "pass": ok,
		"case_damage": snappedf(my_dmg, 0.1), "reference_damage": snappedf(ref_dmg, 0.1),
	}


## One run's per-wave field added up to the waves both runs played, so a castle judgement reads
## the same stretch of the two runs instead of a short run's whole history against a long one's.
func _matched_sum(run: Dictionary, other: Dictionary, field: String) -> float:
	var ws: Dictionary = run.get("wave_stats", {})
	var arr: Array = ws.get(field, [])
	var ow: Dictionary = other.get("wave_stats", {})
	var oarr: Array = ow.get(field, [])
	var n: int = mini(arr.size(), oarr.size())
	var total: float = 0.0
	for i in range(n):
		total += float(arr[i])
	return total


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
	st.tools_useful = _tools_useful
	for id in _unbuy:
		if st.tool_charges.has(id):
			st.tool_charges[id] = 0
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
	# The per-wave record a `matched` measure reads: one number a wave for each counter a card's
	# claim can move, so a case can compare the waves both sides actually played instead of a rate
	# over runs of different lengths (T8.3).
	var wave_stats: Dictionary = {"earned": [], "spawned": [], "enemy_damage": [], "hits": [], "upgrades_bought": [], "upgrade_spend": [], "base_damage": [], "nonlethal_damage": [], "nonlethal_hits": [], "first_hit_damage": [], "first_hit_count": [],
		"keg_damage": [], "frozen": [], "barricade_blocks": [], "peons_raised": [], "swings_stopped": [], "boss_damage": [], "kills": []}
	for w in st.stats.waves:
		var wrow: Dictionary = w
		wave_stats["earned"].append(_sum(wrow.get("earned", {})))
		wave_stats["spawned"].append(float(wrow.get("spawned", 0.0)))
		wave_stats["enemy_damage"].append(float(wrow.get("enemy_damage", 0.0)))
		wave_stats["hits"].append(float(wrow.get("hits", 0.0)))
		wave_stats["upgrades_bought"].append(float(wrow.get("upgrades_bought", 0.0)))
		wave_stats["upgrade_spend"].append(float((wrow.get("spent", {}) as Dictionary).get("upgrade", 0.0)))
		wave_stats["base_damage"].append(float(wrow.get("base_damage", 0.0)))
		wave_stats["nonlethal_damage"].append(float(wrow.get("nonlethal_damage", 0.0)))
		wave_stats["nonlethal_hits"].append(float(wrow.get("nonlethal_hits", 0.0)))
		wave_stats["first_hit_damage"].append(float(wrow.get("first_hit_damage", 0.0)))
		wave_stats["first_hit_count"].append(float(wrow.get("first_hit_count", 0.0)))
		for extra in ["keg_damage", "frozen", "barricade_blocks", "peons_raised", "swings_stopped", "boss_damage"]:
			wave_stats[extra].append(float(wrow.get(extra, 0.0)))
		wave_stats["kills"].append(_sum(wrow.get("kills", {})))
		# the per-source halves of the dictionaries a card's claim usually lands on, so a matched
		# read can name `kills.archer` or `spent.build` and not only the whole bucket (T8.2)
		for part in ["kills", "spent", "earned", "spawned_kind"]:
			var d: Dictionary = wrow.get(part, {})
			for kk in d:
				var key: String = "%s.%s" % [part, String(kk)]
				if not wave_stats.has(key):
					wave_stats[key] = []
				(wave_stats[key] as Array).append(float(d[kk]))
		# every scalar counter the wave log carries, so a matched read can be recomputed from the
		# output for any counter a measure names and not only the ones listed above
		for k in wrow:
			var key: String = String(k)
			var v = wrow[k]
			if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
				continue
			if not wave_stats.has(key):
				wave_stats[key] = []
			(wave_stats[key] as Array).append(float(v))
	var row: Dictionary = {
		"run": index, "seed": seed_value, "threat_tier": threat,
		"difficulty": String(st.difficulty), "run_id": String(st.run_id),
		"deck": _names(deck), "steps": steps, "sim_time": st.t,
		"wave": st.wave, "waves_logged": st.stats.waves.size(), "over": st.over, "outcome": String(st.outcome),
		"base_hp": st.base_hp, "base_max": st.base_max, "castle_level": st.castle_level,
		"coins": st.player.coins,
		"earned": _clean(st.stats.earned), "spent": _clean(st.stats.spent),
		"kills": _clean(st.stats.kills), "base_damage": st.stats.base_damage, "arrows": st.stats.arrows,
		"boss_damage": snappedf(st.stats.boss_damage, 0.001), "boss_damage_src": _clean(st.stats.boss_damage_src), "cleave_multi": st.stats.cleave_multi,
		"frozen": st.stats.frozen, "barricade_blocks": st.stats.barricade_blocks,
		"keg_damage": snappedf(st.stats.keg_damage, 0.001), "peons_raised": st.stats.peons_raised,
		"swings_stopped": st.stats.swings_stopped,
		"upgrades_bought": st.stats.upgrades_bought,
		"nonlethal_damage": st.stats.nonlethal_damage, "nonlethal_hits": st.stats.nonlethal_hits,
		"first_hit_damage": st.stats.first_hit_damage, "first_hit_count": st.stats.first_hit_count, "wave_stats": wave_stats,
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


## A run statistic per wave over a list of runs. Per wave and not per run, because the two sides do
## not have to end on the same wave, and a card that buys waves would otherwise look like a card
## that bought the statistic.
func _per_wave(runs: Array, field: String) -> float:
	return _rate(runs, field, "")


## A run statistic over a list of runs, per wave or per unit of a second field. A field may name a
## key inside a counter, `spent.upgrade`, which is how a card that changes a price is read on the
## one counter the price already lands in (T8.3).
func _rate(runs: Array, field: String, per: String) -> float:
	var total: float = 0.0
	var div: float = 0.0
	for run in runs:
		total += _stat(run, field)
		div += _stat(run, per) if per != "" else float(run["waves_logged"])
	return total / div if div > 0.0 else 0.0


## The same statistic read on the waves both sides played: for each seed the case run and its
## reference are cut at the shorter of the two, so a card that keeps the run alive is not read as
## a card that bought the statistic. A per-wave rate is not enough on its own, because a run that
## reaches wave 20 carries bigger numbers in every wave than one that died at wave 12, and a deck
## is exactly what decides which of those a run does (T8.3).
## Returns [the case's value, the reference's value].
func _matched(runs: Array, reference: Array, field: String, per: String, from_wave: int = 1, to_wave: int = 0) -> Array:
	var mine: float = 0.0
	var mine_div: float = 0.0
	var theirs: float = 0.0
	var theirs_div: float = 0.0
	for i in range(runs.size()):
		var a: Dictionary = runs[i].get("wave_stats", {})
		var b: Dictionary = reference[i].get("wave_stats", {}) if i < reference.size() else {}
		var a_field: Array = a.get(field, [])
		var b_field: Array = b.get(field, [])
		var a_per: Array = a.get(per, []) if per != "" else []
		var b_per: Array = b.get(per, []) if per != "" else []
		var n: int = mini(a_field.size(), b_field.size())
		if to_wave > 0:
			n = mini(n, to_wave)
		var first: int = maxi(0, from_wave - 1)
		for w in range(first, n):
			mine += float(a_field[w])
			theirs += float(b_field[w])
			if per != "":
				mine_div += float(a_per[w]) if w < a_per.size() else 0.0
				theirs_div += float(b_per[w]) if w < b_per.size() else 0.0
			else:
				mine_div += 1.0
				theirs_div += 1.0
	var case_value: float = mine / mine_div if mine_div > 0.0 else 0.0
	var ref_value: float = theirs / theirs_div if theirs_div > 0.0 else 0.0
	return [case_value, ref_value]


func _stat(run: Dictionary, field: String) -> float:
	var v = run.get(field, 0.0)
	if field.find(".") > 0:
		var parts: PackedStringArray = field.split(".")
		v = run.get(parts[0], {})
		for i in range(1, parts.size()):
			if typeof(v) != TYPE_DICTIONARY:
				return 0.0
			v = (v as Dictionary).get(parts[i], 0.0)
	if typeof(v) == TYPE_DICTIONARY:
		return _sum(v)
	return float(v)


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
