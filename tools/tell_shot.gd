extends SceneTree
## Stages the three behaviour tells and captures each one, for judging them at phone size.
##
##   xvfb-run -a -s "-screen 0 400x860x24" godot --rendering-driver opengl3 \
##       --resolution 375x812 --script tools/tell_shot.gd -- --out /tmp/tells
##
## The board is a real run and a real wave; only the state each tell reads is set by hand
## (`EnemyState.healed`, `EnemyState.lunge`, `EnemyState.submerged`, `BuildingState.disabled_t`),
## with the numbers the simulation itself writes, so what is captured is the render path the
## game uses and not a mock. Subjects are placed by unprojecting the screen points they should
## appear at, so the shot is framed by the camera that takes it. Frustum culling is off, the
## same switch the perf probe uses, so a staged subject is drawn wherever it stands.
## Nothing here is imported by the game.
##
## Writes PATH-heal.png, PATH-burrow.png and PATH-hex.png.

const WORLD := "res://scenes/world.tscn"
const Bench := preload("res://tools/world_bench.gd")
const WAVE := 6
const SEED := 2026
## Where the subjects stand, in the phone view: a row on the sand in front of the castle.
const ROW_Y := 452.0
const ROW_X := [100.0, 166.0, 232.0]

var _out := "/tmp/tells"
var _world: Node = null
var _st: SimState = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			_out = args[i + 1]
			i += 1
		i += 1
	_st = Bench.play_to_wave(SEED, WAVE)
	Bench.spawn_ring(_st, 14, 0.55)
	Bench.advance(_st, 3.0)
	var packed := load(WORLD) as PackedScene
	_world = packed.instantiate()
	_world.autostart = false
	_world.autopilot = false
	_world.show_debug = false
	get_root().add_child(_world)
	# the world listens to the game autoload, and on the title screen that autoload abandons
	# its run a frame or two after boot, which swaps the board for the showcase. A capture tool
	# wants the board it was handed, so it unhooks that and keeps its own state
	var game: Object = _world.get("_game")
	if game != null:
		if game.is_connected("run_started", Callable(_world, "_on_run_started")):
			game.disconnect("run_started", Callable(_world, "_on_run_started"))
		if game.is_connected("run_abandoned", Callable(_world, "_on_run_abandoned")):
			game.disconnect("run_abandoned", Callable(_world, "_on_run_abandoned"))
	_world.showcase = false
	_world.attach(_st)
	# the shot tool draws every staged subject, wherever the rig's frustum happens to be this
	# frame; the perf probe uses the same switch. This is a capture aid, not a game setting
	var pool: EnemyPool = _world.get_node_or_null("Enemies") as EnemyPool
	if pool != null:
		pool.cull = false
	var hud := _world.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = false
	_run()


func _camera() -> Camera3D:
	return _world.rig.camera


## The board point that appears at this screen pixel, on the ground plane.
func _ground_at(screen: Vector2) -> Vector2:
	var cam := _camera()
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if absf(dir.y) < 0.00001:
		return Vector2(_st.bal.base_x, _st.bal.base_y)
	var t := -from.y / dir.y
	var p := from + dir * t
	return Vector2(p.x, p.z)


## Living enemies moved onto the row the shot is framed around.
func _gather(count: int) -> Array:
	var pool: Array = []
	for e in _st.enemies:
		if not e.dead:
			pool.append(e)
	var picked: Array = pool.slice(0, mini(count, pool.size()))
	for i in range(picked.size()):
		var e = picked[i]
		var p := _ground_at(Vector2(ROW_X[mini(i, ROW_X.size() - 1)], ROW_Y))
		e.x = p.x
		e.y = p.y
		e.hp = e.max_hp * 0.6
	return picked


func _run() -> void:
	for _f in range(10):
		await process_frame
	# whatever the world is drawing is what gets staged: the board it renders is the subject
	_st = _world.state

	# 1. the heal: green on whoever was healed, a swell on the caster beside them. Captured on
	# the next drawn frame, because the state decays at the run's own rate (a headless frame is
	# a tenth of a second, so three frames is most of the flash)
	var group := _gather(3)
	for e in group:
		e.healed = _st.bal.enemy_heal_flash
	if not group.is_empty():
		group[0].lunge = _st.bal.enemy_lunge_cast
	await _capture("heal")

	# 2. the burrow: bodies under the board, bars gone with them
	var burrowers := _gather(3)
	for e in burrowers:
		e.submerged = true
		e.sub_t = 60.0
	for _f in range(4):
		await process_frame
	for e in burrowers:
		e.submerged = true
		e.sub_t = 60.0
	await _capture("burrow")

	# the board goes back to normal before the hex shot, so the only tell on it is the hex
	for e in burrowers:
		e.submerged = false
		e.sub_t = 0.0
	for _f in range(2):
		await process_frame
	# 3. the hex: the tower nearest the middle of the view switched off, flat violet until it
	# wakes. Everything the player owns goes violet, so the shot shows the one that matters
	var middle := Vector2(187.0, 400.0)
	var best = null
	var best_d := 1e9
	for b in _st.buildings:
		var d: float = _camera().unproject_position(Vector3(b.x, 1.0, b.y)).distance_to(middle)
		if d < best_d:
			best_d = d
			best = b
	if best != null:
		best.disabled_t = 30.0
	for _f in range(2):
		await process_frame
	if best != null:
		best.disabled_t = 30.0
	await _capture("hex")
	print("tell_shot: healed %d, burrowed %d, hexed %d (nearest tower %.0f px from centre)" % [
		group.size(), burrowers.size(), 1 if best != null else 0, best_d])
	quit(0)


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var path := "%s-%s.png" % [_out, name]
	var err := img.save_png(path)
	if err != OK:
		printerr("tell_shot: could not write %s (error %d)" % [path, err])
		return
	print("tell_shot: %s %dx%d" % [path, img.get_width(), img.get_height()])
