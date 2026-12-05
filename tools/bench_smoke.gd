extends SceneTree
## Every bench case, played once, to see that it runs and throws nothing (T10.2's sweep).
##
## Usage:  godot --headless --path . --script tools/bench_smoke.gd -- --case tests/bench/cases/apprentice.json
##         godot --headless --path . --script tools/bench_smoke.gd -- --case apprentice --steps 45000
##
## One case, in its own process, so a case that dies takes only itself down: the shell loop that
## calls this over `tests/bench/cases/*.json` is the sweep, and a case that exits non-zero is a
## case that threw. It plays the case's deck at each level the case names, with the case's first
## seed and `--steps` (45,000 by default, about a fifth of a full run) because this checks that a
## case runs, not what its median is: `bench_runner --case` owns the median.
##
## Exit: 0 the case played every level, 1 a level threw, 2 the case could not run at all.

const DT := 1.0 / 60.0

var _args: Dictionary = {}


func _init() -> void:
	_parse(OS.get_cmdline_user_args())
	var which: String = String(_args.get("case", ""))
	if which == "":
		print("bench_smoke: give --case <id|path>")
		quit(2)
		return
	quit(_run(which))


func _run(which: String) -> int:
	var case_path: String = which
	if not case_path.begins_with("res://") and not case_path.begins_with("/"):
		case_path = "res://tests/bench/cases/%s.json" % which
	var file: FileAccess = FileAccess.open(case_path, FileAccess.READ)
	if file == null:
		print("bench_smoke: %s: cannot open" % case_path)
		return 2
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		print("bench_smoke: %s: not a case object" % case_path)
		return 2
	var case: Dictionary = parsed
	var deck: Array = case.get("deck", [])
	var levels: Array = case.get("levels", [1])
	var seeds: Array = case.get("seeds", [1])
	var threat: int = int(case.get("threat", 0))
	var difficulty: String = String(case.get("difficulty", "normal"))
	var run_id: String = String(case.get("run", "threat"))
	var hero_id: StringName = StringName(String(case.get("hero", "")))
	var hero_level: int = int(case.get("hero_level", 1))
	var tool_ids: Array = []
	for t in case.get("tools", []):
		tool_ids.append(StringName(String(t)))
	var steps: int = mini(int(case.get("steps", 200000)), int(_args.get("steps", 45000)))
	var seed_value: int = int(seeds[0]) if not seeds.is_empty() else 1

	var catalog: DataRegistry = Sim.catalog()
	if catalog == null or not catalog.threats.has(threat):
		print("bench_smoke: %s: no ThreatDef for tier %d" % [case_path, threat])
		return 2

	for level in levels:
		var level_map: Dictionary = {}
		var card: String = String(case.get("card", ""))
		if card != "":
			level_map[StringName(card)] = int(level)
		var st: SimState = Sim.create(seed_value, threat, deck, null, StringName(difficulty), StringName(run_id), null, level_map, hero_id, hero_level, tool_ids)
		var dir: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
		for i in range(steps):
			SimAutopilot.resolve_offer(st)
			SimAutopilot.steer(st, dir)
			Sim.step(st, DT, dir[0], dir[1])
			SimAutopilot.economy(st)
			if st.over:
				break
		print("bench_smoke: %s level %d: played %d steps, wave %d, %s, coins %d, tool spend %s" % [
			case_path.get_file().get_basename(), int(level), int(mini(steps, int(st.t / DT))),
			st.wave, "over" if st.over else "running", int(st.player.coins),
			str(st.stats.spent.get("tool", 0))])
	return 0


func _parse(argv: PackedStringArray) -> void:
	var i: int = 0
	while i < argv.size():
		var a: String = argv[i]
		if a.begins_with("--"):
			var key: String = a.substr(2)
			if i + 1 < argv.size() and not argv[i + 1].begins_with("--"):
				_args[key] = argv[i + 1]
				i += 2
				continue
			_args[key] = true
		i += 1
