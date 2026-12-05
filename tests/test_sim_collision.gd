extends SceneTree
## coinkeep E2, T2.1: the collision and prop cases, against the prototype for a fixed seed.
##
## Usage:  godot --headless --script tests/test_sim_collision.gd
## Exit:   0 every case matches the recorded prototype run, 1 a case differs, 2 could not run.
##
## The fixtures in tests/fixtures/ were recorded from the prototype itself, so this test
## answers one question: does the port place scenery, and resolve the castle box and the
## solids, the same way the prototype did for the same seed?

const PROPS_PATH := "res://tests/fixtures/props.json"
const COLLISION_PATH := "res://tests/fixtures/collision.json"
const RNG_PATH := "res://tests/fixtures/rng.json"
## The fixtures store six decimals, and two runtimes computing the same expression can differ
## in the last bit, so a value that went through the file can sit a few millionths away. Ten
## millionths of a tile is far below anything a player or the simulation can notice.
const TOL := 1e-5
const MAX_REPORTED := 20

var problems: Array[String] = []
var checks: int = 0


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_sim_collision: coinkeep collision and prop parity")
	var bal: Balance = Sim.balance()
	if bal == null:
		print("test_sim_collision: ERROR data/balance.tres did not load as a Balance")
		print("test_sim_collision: RESULT: FAIL")
		return 2
	_check_rng()
	var st: SimState = _check_props(bal)
	if st != null:
		_check_collision(bal, st)
	if problems.is_empty():
		print("test_sim_collision: %d checks, 0 problems" % checks)
		print("test_sim_collision: RESULT: PASS")
		return 0
	for i in range(mini(problems.size(), MAX_REPORTED)):
		print(problems[i])
	if problems.size() > MAX_REPORTED:
		print("... and %d more" % (problems.size() - MAX_REPORTED))
	print("test_sim_collision: %d checks, %d problems" % [checks, problems.size()])
	print("test_sim_collision: RESULT: FAIL")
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


## The generator itself: the same seed must produce the same draws as the reference run,
## because every prop position and every spawn depends on it.
func _check_rng() -> void:
	var fx: Dictionary = SimFixtures.load_json(RNG_PATH)
	if fx.is_empty():
		_fail("%s is missing or unreadable" % RNG_PATH)
		return
	for seed_key in fx["seeds"]:
		var rng := SimRng.new(int(seed_key))
		var draws: Array = fx["seeds"][seed_key]
		for i in range(draws.size()):
			_expect_near(rng.next_float(), float(draws[i]), "rng seed %s draw %d" % [seed_key, i])


## Scenery placement for a fixed seed: the same props, the same solids, the same pads.
func _check_props(bal: Balance) -> SimState:
	var fx: Dictionary = SimFixtures.load_json(PROPS_PATH)
	if fx.is_empty():
		_fail("%s is missing or unreadable" % PROPS_PATH)
		return null
	var st: SimState = Sim.create(int(fx["seed"]), 0, [], bal)
	_expect(st.props.size() == (fx["props"] as Array).size(),
		"prop count: got %d want %d" % [st.props.size(), (fx["props"] as Array).size()])
	_expect(st.solids.size() == (fx["solids"] as Array).size(),
		"solid count: got %d want %d" % [st.solids.size(), (fx["solids"] as Array).size()])
	var count: int = mini(st.props.size(), (fx["props"] as Array).size())
	for i in range(count):
		var got: SimState.PropState = st.props[i]
		var want: Dictionary = fx["props"][i]
		_expect(String(got.model) == String(want["model"]), "prop %d model: got %s want %s" % [i, got.model, want["model"]])
		_expect_near(got.x, float(want["x"]), "prop %d x" % i)
		_expect_near(got.y, float(want["y"]), "prop %d y" % i)
		_expect_near(got.rot, float(want["rot"]), "prop %d rot" % i)
		_expect_near(got.scale, float(want["scale"]), "prop %d scale" % i)
	var solid_count: int = mini(st.solids.size(), (fx["solids"] as Array).size())
	for i in range(solid_count):
		var got: SimState.SolidState = st.solids[i]
		var want: Dictionary = fx["solids"][i]
		_expect_near(got.x, float(want["x"]), "solid %d x" % i)
		_expect_near(got.y, float(want["y"]), "solid %d y" % i)
		_expect_near(got.r, float(want["r"]), "solid %d r" % i)
		_expect_near(got.hx, float(want["hx"]), "solid %d hx" % i)
		_expect_near(got.hy, float(want["hy"]), "solid %d hy" % i)
	var pads_want: Array = fx["pads"]
	_expect(st.pads.size() == pads_want.size(), "pad count: got %d want %d" % [st.pads.size(), pads_want.size()])
	for i in range(mini(st.pads.size(), pads_want.size())):
		var got: SimState.PadState = st.pads[i]
		var want: Dictionary = pads_want[i]
		_expect(got.id == int(want["id"]), "pad %d id: got %d want %d" % [i, got.id, int(want["id"])])
		_expect_near(got.x, float(want["x"]), "pad %d x" % i)
		_expect_near(got.y, float(want["y"]), "pad %d y" % i)
		_expect_near(got.cost, float(want["cost"]), "pad %d cost" % i)
		_expect(got.unlock == int(want["unlock"]), "pad %d unlock: got %d want %d" % [i, got.unlock, int(want["unlock"])])
		_expect(got.repeat == bool(want["repeat"]), "pad %d repeat" % i)
		_expect(got.active == bool(want["active"]), "pad %d active" % i)
		# a build plot carries its tower; the prototype's pad table names it as the type
		var want_type: String = String(want["type"])
		if got.kind == &"build":
			_expect(String(got.tower_type) == want_type, "pad %d tower: got %s want %s" % [i, got.tower_type, want_type])
		else:
			_expect(String(got.kind) == want_type, "pad %d kind: got %s want %s" % [i, got.kind, want_type])
	_expect_near(st.base_hp, float(fx["base_hp"]), "base hp")
	_expect_near(st.player.x, float(fx["player"]["x"]), "player start x")
	_expect_near(st.player.y, float(fx["player"]["y"]), "player start y")
	return st


## The castle box, the corner waypoints, the solid cores and gaps, and the push-out.
func _check_collision(bal: Balance, st: SimState) -> void:
	var fx: Dictionary = SimFixtures.load_json(COLLISION_PATH)
	if fx.is_empty():
		_fail("%s is missing or unreadable" % COLLISION_PATH)
		return

	var crosses: Array = fx["crosses"]
	for i in range(crosses.size()):
		var c: Dictionary = crosses[i]
		var a: Array = c["a"]
		var b: Array = c["b"]
		_expect(SimCollision.crosses_castle(bal, float(a[0]), float(a[1]), float(b[0]), float(b[1])) == bool(c["hit"]),
			"crosses_castle case %d: (%s,%s)-(%s,%s) want %s" % [i, a[0], a[1], b[0], b[1], c["hit"]])

	var waypoints: Array = fx["waypoints"]
	for i in range(waypoints.size()):
		var w: Dictionary = waypoints[i]
		var from: Array = w["from"]
		var goal: Array = w["goal"]
		var out: Array = w["out"]
		SimCollision.waypoint(bal, float(from[0]), float(from[1]), float(goal[0]), float(goal[1]))
		_expect_near(SimCollision.way_x(), float(out[0]), "waypoint %d x" % i)
		_expect_near(SimCollision.way_y(), float(out[1]), "waypoint %d y" % i)

	var gaps: Array = fx["gaps"]
	for i in range(gaps.size()):
		var g: Dictionary = gaps[i]
		var sa: SimState.SolidState = _solid(g["a"])
		var sb: SimState.SolidState = _solid(g["b"])
		var p: Array = g["p"]
		SimCollision.solid_core(sa, float(p[0]), float(p[1]))
		_expect_near(SimCollision._core_x, float(g["core"][0]), "solid_core %d x" % i)
		_expect_near(SimCollision._core_y, float(g["core"][1]), "solid_core %d y" % i)
		_expect_near(SimCollision.solid_gap(sa, sb), float(g["gap"]), "solid_gap %d" % i)

	var avoid: Array = fx["avoid"]
	for i in range(avoid.size()):
		var a: Dictionary = avoid[i]
		var body := SimState.EnemyState.new()
		body.x = float(a["before"][0])
		body.y = float(a["before"][1])
		var dir: Array = a["dir"]
		if bool(a["with_dir"]):
			SimCollision.avoid_solids(st.solids, body, 0.25, float(dir[0]), float(dir[1]), float(a["step"]), int(a["side"]))
		else:
			SimCollision.avoid_solids(st.solids, body, 0.25)
		_expect_near(body.x, float(a["after"][0]), "avoid_solids %d x" % i)
		_expect_near(body.y, float(a["after"][1]), "avoid_solids %d y" % i)


func _solid(v: Array) -> SimState.SolidState:
	var s := SimState.SolidState.new()
	s.x = float(v[0])
	s.y = float(v[1])
	s.r = float(v[2])
	s.hx = float(v[3])
	s.hy = float(v[4])
	return s
