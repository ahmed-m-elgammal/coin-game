extends SceneTree
## coinkeep determinism test. CI entry point for the rules in docs/ARCHITECTURE.md 7.2 and 7.3.
##
## Usage:  godot --headless --script tests/test_determinism.gd
## Exit:   0 nothing to test or the run replays identically, 1 a determinism rule is broken,
##         2 could not run.
##
## Staged, so it is a real test the moment the simulation appears and needs no workflow edit:
##
##   S0  no res://sim                       -> skip, exit 0
##   S1  static rules over every .gd in sim  -> runs as soon as sim/ exists
##   S2  replay: the same seed twice must produce the same hash, and two seeds must not
##                                          -> runs as soon as Sim.replay_hash() exists (T2.3)
##
## S1 rules:
##   R1  no global RNG. randf(), randi(), randi_range(), randf_range(), randomize(),
##       seed(), and the global-RNG array helpers .shuffle() and .pick_random() are all
##       banned: the run's generator is state.rng (ARCHITECTURE 7.2, 7.3)
##   R2  no wall clock. Time.get_ticks_*(), OS.get_ticks_*(), Time.get_unix_time_from_system()
##       and the *_from_system date helpers are banned: the step is the only clock
##   R3  no await inside sim/. A step that yields is not a step
##   R4  RandomNumberGenerator.new() only in sim/rng.gd, the one place that owns the seed
##   R5  no Node lifecycle, no signals, no timers inside sim/. It is a pure function over
##       SimState, driven by Sim.step (agents.md section 4)
##
## S2 contract, and the one thing the simulation must expose for CI to test it:
##   sim/sim.gd:  static func replay_hash(seed: int, threat_tier: int, deck: Array[StringName]) -> int
## It plays the same fixed input timeline and returns a hash of SimState.events and of the
## world each frame (wave, castle, player, every live enemy's kind, position and health). The
## test calls it twice per seed and fails when the two hashes differ, and fails when two
## different seeds hash the same, because a hash that ignores the generator is not evidence
## that the generator is deterministic. T2.3 adds it. Once sim/rng.gd
## exists (T2.3's own deliverable) a missing replay_hash is a failure, not a warning, so this
## cannot quietly stay a static-only check after the sim is playable.
##
## Nothing here is game logic and nothing here holds a balance number.

const EXIT_PASS := 0
const EXIT_PROBLEMS := 1
const EXIT_ERROR := 2

const SIM_DIR := "res://sim"
const SIM_SCRIPT := "res://sim/sim.gd"
const RNG_SCRIPT := "res://sim/rng.gd"

## global RNG functions: banned everywhere in sim/
const BANNED_GLOBAL_CALLS := [
	"randi", "randf", "randi_range", "randf_range", "randf_range", "randomize", "seed",
]
## methods that draw from the global RNG even though they are method calls
const BANNED_METHOD_CALLS := ["shuffle", "pick_random"]
## wall clock and system time: banned everywhere in sim/
const BANNED_CLOCK := [
	"Time.get_ticks_msec", "Time.get_ticks_usec",
	"Time.get_unix_time_from_system", "Time.get_unix_time_from_datetime_string",
	"Time.get_datetime_dict_from_system", "Time.get_date_dict_from_system",
	"Time.get_time_dict_from_system",
	"OS.get_ticks_msec", "OS.get_ticks_usec", "OS.get_unix_time",
]
## the replay seeds. Two tiers and three seeds is enough to catch an unseeded draw. The second
## tier is the highest one the data set defines: E4 ships tier 0, and the ladder (T13.5) adds
## the rest, so the test widens on its own as the tiers land instead of asking for a tier that
## has no ThreatDef.
const REPLAY_SEEDS := [1, 7, 12345]

var problems: Array[String] = []
var warnings: Array[String] = []
var files_scanned := 0
var lines_scanned := 0


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_determinism: coinkeep determinism test")
	if not FileAccess.file_exists("res://project.godot"):
		_skip("no res://project.godot yet (T0.1)")
		return EXIT_PASS
	if not DirAccess.dir_exists_absolute(SIM_DIR):
		_skip("no res://sim yet (T2.1 onward)")
		return EXIT_PASS
	_scan(SIM_DIR)
	_check_replay()
	return _report()


func _skip(reason: String) -> void:
	print("test_determinism: SKIP - %s" % reason)
	print("test_determinism: RESULT: PASS (nothing to test)")


func _report() -> int:
	for w in warnings:
		print(w)
	for p in problems:
		print(p)
	if problems.is_empty():
		print("test_determinism: %d files, %d lines, 0 problems" % [files_scanned, lines_scanned])
		print("test_determinism: RESULT: PASS")
		return EXIT_PASS
	print("test_determinism: %d files, %d lines, %d problems" % [files_scanned, lines_scanned, problems.size()])
	print("test_determinism: RESULT: FAIL")
	return EXIT_PROBLEMS


func _problem(rel: String, line: int, rule: String, message: String) -> void:
	problems.append("ERROR %s: %s %s" % [_at(rel, line), rule, message])


func _warn(rel: String, line: int, rule: String, message: String) -> void:
	warnings.append("WARN  %s: %s %s" % [_at(rel, line), rule, message])


func _at(rel: String, line: int) -> String:
	return rel if line <= 0 else "%s:%d" % [rel, line]


func _scan(dir_path: String) -> void:
	var dirs := DirAccess.get_directories_at(dir_path)
	dirs.sort()
	for d in dirs:
		_scan("%s/%s" % [dir_path, d])
	var files := DirAccess.get_files_at(dir_path)
	files.sort()
	for f in files:
		if f.get_extension() == "gd":
			_scan_file("%s/%s" % [dir_path, f])


func _scan_file(abs_path: String) -> void:
	var rel := abs_path.trim_prefix("res://")
	var text := _read(abs_path)
	if text.is_empty():
		return
	files_scanned += 1
	var is_rng := abs_path == RNG_SCRIPT
	var line_no := 0
	for raw_line in text.split("\n"):
		line_no += 1
		lines_scanned += 1
		var code := _code_part(raw_line)
		if code.strip_edges().is_empty():
			continue
		for name in BANNED_GLOBAL_CALLS:
			if _calls_global(code, name):
				_problem(rel, line_no, "R1", "global RNG call %s(); the run's generator is state.rng (ARCHITECTURE 7.3)" % name)
		for name in BANNED_METHOD_CALLS:
			if code.contains(".%s(" % name):
				_problem(rel, line_no, "R1", ".%s() draws from the global RNG; sort a copy of an Array of ids instead (ARCHITECTURE 7.2)" % name)
		for name in BANNED_CLOCK:
			if code.contains(name):
				_problem(rel, line_no, "R2", "wall clock call %s; the fixed step is the only clock (ARCHITECTURE 7.2)" % name)
		if code.contains("await ") or code.contains("await("):
			_problem(rel, line_no, "R3", "await inside sim/; a step that yields is not a step (ARCHITECTURE 7.2)")
		if not is_rng and code.contains("RandomNumberGenerator.new("):
			_problem(rel, line_no, "R4", "RandomNumberGenerator.new() outside sim/rng.gd; one generator lives on the state (ARCHITECTURE 7.2)")
		if code.contains("func _process(") or code.contains("func _physics_process("):
			_problem(rel, line_no, "R5", "Node lifecycle in sim/; the sim is stepped by Sim.step, not by the engine (agents.md 4)")
		if code.contains("Timer.new("):
			_problem(rel, line_no, "R5", "timer in sim/; time is the fixed step (agents.md 4)")
		if code.strip_edges().begins_with("signal "):
			_problem(rel, line_no, "R5", "signal in sim/; the sim publishes one events array, drained per frame (agents.md 4)")


## True when `name` is called as a bare function, not as a method or a longer identifier.
func _calls_global(code: String, name: String) -> bool:
	var needle := "%s(" % name
	var from := 0
	while true:
		var at := code.find(needle, from)
		if at < 0:
			return false
		if at == 0:
			return true
		var before := code[at - 1]
		var is_member := before == "." or before == "_"
		var is_word := (before >= "a" and before <= "z") or (before >= "A" and before <= "Z") or (before >= "0" and before <= "9")
		if not is_member and not is_word:
			return true
		from = at + 1
	return false


## Drops a trailing comment, leaving string literals alone.
func _code_part(line: String) -> String:
	var out := ""
	var quote := ""
	var i := 0
	while i < line.length():
		var c := line[i]
		if not quote.is_empty():
			if c == "\\":
				out += c
				i += 1
				if i < line.length():
					out += line[i]
				i += 1
				continue
			if c == quote:
				quote = ""
			out += c
			i += 1
			continue
		if c == "\"" or c == "'":
			quote = c
			out += c
			i += 1
			continue
		if c == "#":
			break
		out += c
		i += 1
	return out


## S2: play the same seed twice through the simulation and compare the event hash.
func _check_replay() -> void:
	if not FileAccess.file_exists(SIM_SCRIPT):
		_warn("sim/sim.gd", 0, "S2", "not present yet; replay not run (T2.1)")
		return
	var script: Script = load(SIM_SCRIPT)
	if script == null:
		_warn("sim/sim.gd", 0, "S2", "could not be loaded; replay not run")
		return
	if not _has_method(script, "replay_hash"):
		if FileAccess.file_exists(RNG_SCRIPT):
			_problem("sim/sim.gd", 0, "S2", "sim/rng.gd exists but replay_hash() does not; T2.3 is not done until the same seed replays to the same event hash")
		else:
			_warn("sim/sim.gd", 0, "S2", "no replay_hash() yet; replay not run (T2.3)")
		return
	for tier in _replay_tiers():
		# a hash that is the same for every seed proves nothing: it cannot see the generator
		# at all. The first seed's hash is the baseline the others must differ from.
		var seen: Dictionary = {}
		for seed_value in REPLAY_SEEDS:
			var deck: Array[StringName] = []
			var first: Variant = _call_replay(script, seed_value, tier, deck)
			var second: Variant = _call_replay(script, seed_value, tier, deck)
			if first == null or second == null:
				_problem("sim/sim.gd", 0, "S2", "replay_hash() failed for seed %d tier %d" % [seed_value, tier])
				continue
			if str(first) != str(second):
				_problem("sim/sim.gd", 0, "S2", "seed %d tier %d replayed to two different event hashes (%s, %s)" % [seed_value, tier, str(first), str(second)])
			var key: String = str(first)
			if seen.has(key):
				_problem("sim/sim.gd", 0, "S2", "seeds %d and %d replay to the same hash at tier %d (%s); the replay does not depend on the generator" % [int(seen[key]), seed_value, tier, key])
			else:
				seen[key] = seed_value


## The tiers the replay check runs at: 0 always, and the highest tier in the data set when it
## is above 0. Read from the published registry, so the choice is data, not a constant.
func _replay_tiers() -> Array:
	var high: int = 0
	var reg: DataRegistry = Sim.catalog()
	if reg != null:
		for tier in reg.threats.keys():
			high = maxi(high, int(tier))
	return [0, high] if high > 0 else [0]


func _call_replay(script: Script, seed_value: int, tier: int, deck: Array[StringName]) -> Variant:
	if script.can_instantiate():
		return script.new().call("replay_hash", seed_value, tier, deck)
	return script.call("replay_hash", seed_value, tier, deck)


func _has_method(script: Script, method: String) -> bool:
	for m in script.get_script_method_list():
		if m.get("name", "") == method:
			return true
	return false


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()
