extends SceneTree
## coinkeep E2, T2.2: a scripted 20-segment input timeline, frame for frame against the
## prototype's recorded run.
##
## Usage:  godot --headless --script tests/test_sim_timeline.gd
## Exit:   0 the port reproduces the recorded run, 1 it diverges, 2 could not run.
##
## Each fixture is 60 seconds of the prototype stepping its own simulation at 1/60 s with a
## fixed 20-segment stick timeline, sampled every 6th frame. The port has to agree on where
## every enemy and the player are, on the wave clock, on the castle's health and on the coins,
## for the whole minute. One tile of drift is a different game; a thousandth is float noise.

const FIXTURES := [
	"res://tests/fixtures/timeline_2026.json",
	"res://tests/fixtures/timeline_777.json",
]
## A thousandth of a tile: far below a pixel at the port's 36 px per tile, and far above the
## last-bit differences between two libm implementations.
const TOL := 1e-3
const MAX_REPORTED := 25

var problems: Array[String] = []
var checks: int = 0


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_sim_timeline: coinkeep simulation parity over a scripted input timeline")
	var bal: Balance = Sim.balance()
	if bal != null:
		# Parity is with the prototype's recorded enemy paths. Two shipped numbers are deliberate
		# departures from the prototype and are not regressions, so the recording is replayed on a
		# copy with them at the prototype's values: `enemy_knockback` (the feel change, see
		# DECISIONS.md) and `opening_counts` (the first two waves are gentler than the curve, so a
		# new player meets the card offer before the wall).
		bal = bal.duplicate()
		bal.enemy_knockback = 0.0
		bal.opening_counts.clear()
	if bal == null:
		print("test_sim_timeline: ERROR data/balance.tres did not load as a Balance")
		print("test_sim_timeline: RESULT: FAIL")
		return 2
	for path in FIXTURES:
		_run_fixture(path, bal)
	if problems.is_empty():
		print("test_sim_timeline: %d checks, 0 problems" % checks)
		print("test_sim_timeline: RESULT: PASS")
		return 0
	for i in range(mini(problems.size(), MAX_REPORTED)):
		print(problems[i])
	if problems.size() > MAX_REPORTED:
		print("... and %d more" % (problems.size() - MAX_REPORTED))
	print("test_sim_timeline: %d checks, %d problems" % [checks, problems.size()])
	print("test_sim_timeline: RESULT: FAIL")
	return 1


func _fail(message: String) -> void:
	problems.append("ERROR %s" % message)


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		_fail(message)


func _expect_near(got: float, want: float, message: String) -> void:
	checks += 1
	if not SimFixtures.near(got, want, TOL):
		_fail("%s: got %s want %s" % [message, SimFixtures.fmt(got), SimFixtures.fmt(want)])


func _run_fixture(path: String, bal: Balance) -> void:
	var fx: Dictionary = SimFixtures.load_json(path)
	if fx.is_empty():
		_fail("%s is missing or unreadable" % path)
		return
	var label: String = path.get_file().get_basename()
	var st: SimState = Sim.create(int(fx["seed"]), 0, [], bal)
	var segments: Array = fx["segments"]
	var per_segment: int = int(fx["frames_per_segment"])
	var total: int = int(fx["total_frames"])
	var sample_every: int = int(fx["sample_every"])
	var samples: Array = fx["samples"]
	var dt: float = Sim.step_dt(st)
	var sample_index: int = 0
	for f in range(total):
		var dir: Array = segments[f / per_segment]
		Sim.step(st, dt, float(dir[0]), float(dir[1]))
		if f % sample_every != 0:
			continue
		if sample_index >= samples.size():
			_fail("%s: recorded run has fewer samples than frames" % label)
			return
		_compare_sample(label, f, st, samples[sample_index])
		sample_index += 1
	_compare_end(label, st, fx["end"])


func _compare_sample(label: String, f: int, st: SimState, want: Dictionary) -> void:
	var at: String = "%s frame %d" % [label, f]
	_expect(st.wave == int(want["wave"]), "%s wave: got %d want %d" % [at, st.wave, int(want["wave"])])
	_expect(st.spawn_left == int(want["spawn_left"]), "%s spawn_left: got %d want %d" % [at, st.spawn_left, int(want["spawn_left"])])
	_expect_near(st.player.x, float(want["px"]), "%s player x" % at)
	_expect_near(st.player.y, float(want["py"]), "%s player y" % at)
	_expect_near(st.player.coins, float(want["coins"]), "%s coins" % at)
	_expect_near(st.base_hp, float(want["base_hp"]), "%s base hp" % at)
	# the generator's position is part of the contract: same draws, same order, same state
	_expect(st.rng.draws == int(want["rng_draws"]), "%s rng draws: got %d want %d" % [at, st.rng.draws, int(want["rng_draws"])])
	_expect(st.rng.get_state() == int(want["rng_state"]), "%s rng state: got %d want %d" % [at, st.rng.get_state(), int(want["rng_state"])])
	var enemies: Array = want["enemies"]
	_expect(st.enemies.size() == enemies.size(), "%s enemy count: got %d want %d" % [at, st.enemies.size(), enemies.size()])
	var count: int = mini(st.enemies.size(), enemies.size())
	for i in range(count):
		var got: SimState.EnemyState = st.enemies[i]
		var w: Array = enemies[i]
		var who: String = "%s enemy %d" % [at, i]
		_expect(got.id == int(w[0]), "%s id: got %d want %d" % [who, got.id, int(w[0])])
		_expect(String(got.kind) == String(w[1]), "%s kind: got %s want %s" % [who, got.kind, w[1]])
		_expect_near(got.x, float(w[2]), "%s x" % who)
		_expect_near(got.y, float(w[3]), "%s y" % who)
		_expect_near(got.hp, float(w[4]), "%s hp" % who)
	_expect(st.shots.size() == int(want["shots"]), "%s shots: got %d want %d" % [at, st.shots.size(), int(want["shots"])])
	_expect(st.drops.size() == int(want["drops"]), "%s drops: got %d want %d" % [at, st.drops.size(), int(want["drops"])])
	_expect(st.buildings.size() == int(want["buildings"]), "%s buildings: got %d want %d" % [at, st.buildings.size(), int(want["buildings"])])
	_expect(st.helpers.size() == int(want["helpers"]), "%s helpers: got %d want %d" % [at, st.helpers.size(), int(want["helpers"])])


func _compare_end(label: String, st: SimState, want: Dictionary) -> void:
	_expect(st.wave == int(want["wave"]), "%s end wave: got %d want %d" % [label, st.wave, int(want["wave"])])
	_expect_near(st.t, float(want["t"]), "%s end t" % label)
	_expect_near(st.base_hp, float(want["base_hp"]), "%s end base hp" % label)
	_expect_near(st.base_max, float(want["base_max"]), "%s end base max" % label)
	_expect_near(st.player.coins, float(want["coins"]), "%s end coins" % label)
	_expect(st.enemies.size() == int(want["enemies"]), "%s end enemies: got %d want %d" % [label, st.enemies.size(), int(want["enemies"])])
	_expect(st.drops.size() == int(want["drops"]), "%s end drops: got %d want %d" % [label, st.drops.size(), int(want["drops"])])
	var stats: Dictionary = want["stats"]
	_expect(st.stats.spawned == int(stats["spawned"]), "%s end spawned: got %d want %d" % [label, st.stats.spawned, int(stats["spawned"])])
	_expect_near(st.stats.base_damage, float(stats["base_damage"]), "%s end base damage" % label)
	for key in stats["kills"]:
		_expect_near(float(st.stats.kills.get(key, 0.0)), float(stats["kills"][key]), "%s end kills %s" % [label, key])
	for key in stats["earned"]:
		_expect_near(float(st.stats.earned.get(key, 0.0)), float(stats["earned"][key]), "%s end earned %s" % [label, key])
	for key in stats["spent"]:
		_expect_near(float(st.stats.spent.get(key, 0.0)), float(stats["spent"][key]), "%s end spent %s" % [label, key])
	for key in stats["spawned_kind"]:
		_expect(int(st.stats.spawned_kind.get(key, 0)) == int(stats["spawned_kind"][key]),
			"%s end spawned %s: got %d want %d" % [label, key, int(st.stats.spawned_kind.get(key, 0)), int(stats["spawned_kind"][key])])
