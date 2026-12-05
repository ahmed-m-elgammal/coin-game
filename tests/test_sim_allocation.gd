extends SceneTree
## coinkeep E2: a step must not allocate.
##
## Usage:  godot --headless --script tests/test_sim_allocation.gd
## Exit:   0 the steady state is flat, 1 it grows, 2 could not run.
##
## The game runs 60 steps a second on a mid-range phone, and a garbage-collected allocation in
## the step is a frame drop later. The simulation therefore pools its entity records and
## compacts its arrays in place. This test proves the steady state stays flat by watching the
## engine's live object count across a long run: if the step allocated a record, a dictionary
## or a temporary array per tick, the count would climb and never come back down.
##
## The events array is drained every step here, as the renderer and the HUD drain it once a
## frame; a run that never drained it would grow that one array, on purpose.

const WARMUP_STEPS := 600
const MEASURED_STEPS := 3000
## A few objects may legitimately appear as the run goes on (the first kills fill the pools,
## the first wave log appends a dictionary). Anything that scales with the step count is the
## failure this test is looking for.
const EXTRA_OBJECTS_ALLOWED := 8
## The files whose step path may not call .new() at all.
const STEP_FILES := [
	"res://sim/waves.gd", "res://sim/player_sim.gd", "res://sim/enemies.gd",
	"res://sim/towers.gd", "res://sim/projectiles.gd", "res://sim/drops.gd",
	"res://sim/helpers.gd", "res://sim/balance_math.gd", "res://sim/collision.gd",
	"res://sim/wave_log.gd", "res://sim/stats.gd",
]
var problems: Array[String] = []
const DIRS := [[1.0, 0.0], [0.0, 1.0], [-1.0, 0.0], [0.0, -1.0], [0.6, 0.8], [-0.6, 0.8]]


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_sim_allocation: coinkeep per-step allocation")
	var bal: Balance = Sim.balance()
	if bal == null:
		print("test_sim_allocation: ERROR data/balance.tres did not load as a Balance")
		print("test_sim_allocation: RESULT: FAIL")
		return 2
	var st: SimState = Sim.create(4242, 0, [], bal)
	var dt: float = Sim.step_dt(st)
	for f in range(WARMUP_STEPS):
		var dir: Array = DIRS[(f / 120) % DIRS.size()]
		Sim.step(st, dt, float(dir[0]), float(dir[1]))
		st.events.clear()

	var objects_before: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var memory_before: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var started: int = Time.get_ticks_usec()
	for f in range(MEASURED_STEPS):
		var dir: Array = DIRS[(f / 120) % DIRS.size()]
		Sim.step(st, dt, float(dir[0]), float(dir[1]))
		st.events.clear()
	var elapsed_us: int = Time.get_ticks_usec() - started
	var objects_after: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var memory_after: float = Performance.get_monitor(Performance.MEMORY_STATIC)

	var growth: int = objects_after - objects_before
	var per_step_us: float = float(elapsed_us) / float(MEASURED_STEPS)
	print("test_sim_allocation: %d steps in %d ms (%.1f us per step)" % [MEASURED_STEPS, elapsed_us / 1000, per_step_us])
	print("test_sim_allocation: live objects %d -> %d (growth %d over %d steps)" % [objects_before, objects_after, growth, MEASURED_STEPS])
	print("test_sim_allocation: static memory %d -> %d bytes" % [int(memory_before), int(memory_after)])
	print("test_sim_allocation: pools: enemies %d free, drops %d free, shots %d free" % [
		st.enemy_free.size(), st.drop_free.size(), st.shot_free.size()])
	print("test_sim_allocation: entities live: %d enemies, %d drops, %d shots" % [
		st.enemies.size(), st.drops.size(), st.shots.size()])
	_check_no_new_in_step_path()

	# Live objects may grow with the population (each living enemy and coin is one object);
	# what must not happen is growth that scales with the step count.
	var population: int = st.enemies.size() + st.drops.size() + st.shots.size() + st.helpers.size() + st.buildings.size()
	if growth > population + EXTRA_OBJECTS_ALLOWED:
		problems.append("ERROR the step retains %d objects over %d steps with a population of %d" % [growth, MEASURED_STEPS, population])
	if problems.is_empty():
		print("test_sim_allocation: RESULT: PASS")
		return 0
	for p in problems:
		print(p)
	print("test_sim_allocation: RESULT: FAIL")
	return 1


## The other half of the argument: nothing on the step path constructs a record. Every
## entity comes out of a pool, and the only constructors left are Sim.create and the two
## acquire functions.
func _check_no_new_in_step_path() -> void:
	for path in STEP_FILES:
		var text: String = _read(path)
		var current_func: String = ""
		var line_no: int = 0
		for raw in text.split("\n"):
			line_no += 1
			var code: String = raw
			var hash_at: int = code.find("#")
			if hash_at >= 0:
				code = code.substr(0, hash_at)
			var stripped: String = code.strip_edges()
			if stripped.begins_with("func ") or stripped.begins_with("static func "):
				current_func = stripped
			if code.contains(".new("):
				# the two creation paths that are not the step: scenery solids at run start,
				# and the counter snapshot taken once per wave
				if _creation_func(current_func):
					continue
				problems.append("ERROR %s:%d constructs a record on the step path (%s in %s)" % [path, line_no, code.strip_edges(), current_func])
	# sim_state.gd and sim.gd may construct, but only to create the run or to fill a pool
	for path in ["res://sim/sim_state.gd", "res://sim/sim.gd"]:
		var text: String = _read(path)
		var current_func: String = ""
		var line_no: int = 0
		for raw in text.split("\n"):
			line_no += 1
			var code: String = raw
			var hash_at: int = code.find("#")
			if hash_at >= 0:
				code = code.substr(0, hash_at)
			var stripped: String = code.strip_edges()
			if stripped.begins_with("func ") or stripped.begins_with("static func "):
				current_func = stripped
			if code.contains(".new("):
				var allowed: bool = _creation_func(current_func)
				if not allowed:
					problems.append("ERROR %s:%d constructs a record outside create/acquire (%s)" % [path, line_no, current_func])


## The functions allowed to construct a record: run start, pool fills, scenery, and the
## once-per-wave counter snapshot. Everything else runs inside step().
func _creation_func(signature: String) -> bool:
	# complete_pad, _add_helpers and add_upgrade_pad construct on a player event (a pad fills,
	# a helper appears, an upgrade pad is offered), never on the tick. sync_from_mods and its
	# _top_up construct on the same kind of event: a card pick that brings a wolf or a peon
	# (T8.1), which happens between waves and never inside step(). conscript is the same kind:
	# a tool the player presses raises peons, and `Tools.buy` is only called from a press or
	# from the bench's player between steps, never from inside step() (T10.2).
	for prefix in ["func create", "static func create", "func acquire_", "func place_props", "static func place_props", "static func prop_solids", "func snapshot", "static func make", "static func complete_pad", "static func _add_helpers", "static func add_upgrade_pad", "static func sync_from_mods", "static func _top_up", "static func conscript"]:
		if signature.begins_with(prefix):
			return true
	return false


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		problems.append("ERROR %s could not be read" % path)
		return ""
	return f.get_as_text()
