extends SceneTree
## Perf probe: the numbers behind docs/PERF.md, reproducible in two commands.
##
##   godot --headless --script tools/perf_probe.gd
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##       --resolution 1280x720 --script tools/perf_probe.gd -- --render --units 89 --frames 40
##
## CPU mode (headless, no display server, runs in CI): the cost of one call to each per frame
## function in the M0 spike, the cost of instantiating and freeing one character, and the
## transient allocation of each. It measures; it does not assert. The assertions live in
## tests/.
##
## Render mode (needs a display; software rasterisation is enough): draw calls, primitives and
## objects per frame from Performance, sampled after a warmup. Draw call counts do not depend
## on the rasteriser, which is why they are the number worth reading off a laptop. Frame time
## from llvmpipe is a CPU rasteriser number and is reported as such, never as a phone number.
##
## Flags after `--`:
##   --loop            headless frame loop: wall clock ms/frame with the whole scene running
##   --render          render mode instead of CPU mode
##   --units N         spawn N extra characters, so per enemy cost can be divided out
##   --frames N        frames to sample in loop and render mode (default 40)
##   --no-readout      turn the debug Label off (main.tscn exports show_debug = true)
##   --no-grid         hide the M0 measurement grid
##   --max-fps N       override the frame cap, so the battery cost of an uncapped loop can be
##                     measured against the project's 60 (0 means uncapped)
##   --shadow-size N   override the directional shadow atlas size, to attribute the cost of
##                     the engine default (4096) against the project's 1024
##   --ground-shadows  let the four ground meshes cast shadows again, which is what the M0
##                     scene did before the shadow pass was trimmed, so the change can be
##                     attributed instead of guessed at
##   --walk            hold the stick, so the sampled frames show a walking unit
##   --shot PATH       save the last sampled frame as a PNG
##   --parts N         keep only the first N mesh parts visible on each spawned unit. The hero
##                     GLB is seven mesh parts on one material, so this is the draw call
##                     ceiling a merged bake would reach; triangles are not comparable.
##   --scene PATH      measure this scene instead of the M0 spike. `scenes/world.tscn` is the
##                     E5 world: a real run is played to --wave with the bench autopilot and
##                     --enemies more are put on a ring inside the view, so the sampled frame
##                     is the 90 character frame T5.4 and T5.6 are about
##   --wave N          the wave to play to in the world scene (default 3)
##   --enemies N       extra enemies on the ring, inside the view
##   --cull 0|1        the enemy on-screen cull, on by default, so its cost can be attributed
##   --spread N        widen the enemy ring N times, so part of the wave is off screen
##   --seed N          the world run's seed
##
##   --census          also list the visible draw sources of a world frame by owner, each
##                     surface once for colour and once more if it casts a shadow
##
## Exit: 0 ran, 2 could not run.

const MAIN_SCENE := "res://scenes/main.tscn"
const Bench := preload("res://tools/world_bench.gd")
const CHARACTER := "res://scenes/units/character.tscn"
## How many times a per frame function is called to get a per call number. 2000 keeps the
## whole CPU pass under a second and puts the measurement well above timer noise.
const CALL_ITERS := 2000
## Characters to instantiate for the per unit cost, before the --units override.
const INSTANCE_SAMPLE := 90

var _loop := false
var _render := false
var _units := 0
var _frames := 40
var _readout := true
var _grid := true
var _max_fps := -1
var _parts := 0
var _shadow_size := 0
var _ground_shadows := false
var _shot := ""
var _walk := false
## --scene PATH measures a scene other than the M0 spike. `scenes/world.tscn` is the E5 world,
## and it is prepared through tools/world_bench.gd so the frame is a real run.
var _scene := MAIN_SCENE
var _wave := 3
var _enemies := 0
var _cull := true
var _spread := 1.0
var _seed: int = Bench.SEED
var _census := false
var _frame := 0
var _sample_start_usec := 0
var _main: Node = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var arg := args[i]
		var value := ""
		if arg.contains("="):
			value = arg.split("=", true, 1)[1]
			arg = arg.split("=", true, 1)[0]
		elif i + 1 < args.size() and not args[i + 1].begins_with("--"):
			value = args[i + 1]
			i += 1
		match arg:
			"--loop":
				_loop = true
			"--census":
				_census = true
			"--render":
				_render = true
			"--no-readout":
				_readout = false
			"--no-grid":
				_grid = false
			"--units":
				_units = int(value)
			"--frames":
				_frames = int(value)
			"--max-fps":
				_max_fps = int(value)
			"--parts":
				_parts = int(value)
			"--shadow-size":
				_shadow_size = int(value)
			"--ground-shadows":
				_ground_shadows = true
			"--shot":
				_shot = value
			"--walk":
				_walk = true
			"--scene":
				_scene = value
			"--wave":
				_wave = int(value)
			"--enemies":
				_enemies = int(value)
			"--cull":
				_cull = value != "0"
			"--spread":
				_spread = float(value)
			"--seed":
				_seed = int(value)
		i += 1


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1 and _max_fps >= 0:
		Engine.max_fps = _max_fps
	if _frame == 1 and _shadow_size > 0:
		ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/size", _shadow_size)
	if _frame == 1:
		if _render or _loop:
			_start_scene()
		else:
			_run_cpu()
			quit(0)
			return true
		return false
	if not (_render or _loop):
		return false
	if _frame == 3:
		_sample_start_usec = Time.get_ticks_usec()
	if _frame >= 3 + _frames:
		if _render:
			_report_render()
		else:
			_report_loop()
		quit(0)
		return true
	return false


# --- CPU mode -----------------------------------------------------------------------------


func _run_cpu() -> void:
	var t := Time.get_ticks_usec()
	var main: Node = load(MAIN_SCENE).instantiate()
	get_root().add_child(main)
	var boot_usec := Time.get_ticks_usec() - t
	print("== scene boot")
	print("main.tscn instantiate + ready: %.2f ms, nodes %d, static memory %.2f MB" % [
		boot_usec / 1000.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	])

	var spike := main
	var rig := main.get_node("CameraRig")
	var stick: Control = main.find_child("TouchStick", true, false)

	# A held stick, so the walking branch of _physics_process runs. Driven through the same
	# entry point a drag uses rather than by setting the spike's direction, and through call()
	# so a fresh clone without the global class cache still runs the probe.
	stick.call("_set_dir", Vector2(0.7, -0.3))

	print("\n== per call cost, spike")
	var bare: Node = load(MAIN_SCENE).instantiate()
	bare.set("show_debug", false)
	get_root().add_child(bare)
	_measure("_process with the debug readout", func() -> void: spike._process(1.0 / 60.0))
	_measure("_process without the readout", func() -> void: bare._process(1.0 / 60.0))
	_measure("_physics_process walking", func() -> void: spike._physics_process(1.0 / 60.0))
	_measure("CameraRig _process", func() -> void: rig._process(1.0 / 60.0))
	bare.free()

	print("\n== one character, instantiate -> ready -> free")
	var nodes_before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var mem_before := Performance.get_monitor(Performance.MEMORY_STATIC)
	var scene: PackedScene = load(CHARACTER)
	var holder := Node3D.new()
	get_root().add_child(holder)
	var t_inst := 0
	var t_ready := 0
	var peak_mem := mem_before
	var peak_nodes := nodes_before
	for i in 20:
		var a := Time.get_ticks_usec()
		var unit: Node = scene.instantiate()
		t_inst += Time.get_ticks_usec() - a
		a = Time.get_ticks_usec()
		holder.add_child(unit)
		t_ready += Time.get_ticks_usec() - a
		peak_mem = maxf(peak_mem, Performance.get_monitor(Performance.MEMORY_STATIC))
		peak_nodes = maxf(peak_nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		holder.remove_child(unit)
		unit.free()
	print("instantiate: %.1f us   ready (scale + clips): %.1f us   peak static delta %.2f MB" % [
		t_inst / 20.0, t_ready / 20.0, (peak_mem - mem_before) / 1048576.0,
	])
	print("nodes created per unit: %d" % int(peak_nodes - nodes_before))

	print("\n== %d characters alive at once" % INSTANCE_SAMPLE)
	mem_before = Performance.get_monitor(Performance.MEMORY_STATIC)
	var t_all := Time.get_ticks_usec()
	var units: Array[Node] = []
	for i in INSTANCE_SAMPLE:
		var unit: Node = scene.instantiate()
		holder.add_child(unit)
		units.append(unit)
	var all_usec := Time.get_ticks_usec() - t_all
	print("build %d: %.1f ms total, %.2f ms each, static +%.2f MB, nodes +%d" % [
		INSTANCE_SAMPLE, all_usec / 1000.0, all_usec / 1000.0 / INSTANCE_SAMPLE,
		(Performance.get_monitor(Performance.MEMORY_STATIC) - mem_before) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes_before),
	])
	t_all = Time.get_ticks_usec()
	for unit in units:
		holder.remove_child(unit)
		unit.free()
	print("free %d: %.1f ms total, %.2f ms each" % [
		INSTANCE_SAMPLE, (Time.get_ticks_usec() - t_all) / 1000.0,
		(Time.get_ticks_usec() - t_all) / 1000.0 / INSTANCE_SAMPLE,
	])

	print("\n== mesh cost of the hero model (draw calls per unit = surfaces)")
	var probe: Node = scene.instantiate()
	holder.add_child(probe)
	var meshes := probe.find_children("*", "MeshInstance3D", true, false)
	var surfaces := 0
	var tris := 0
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			if idx != null:
				tris += idx.size() / 3
			elif arrays[Mesh.ARRAY_VERTEX] != null:
				tris += arrays[Mesh.ARRAY_VERTEX].size() / 3
	print("MeshInstance3D nodes %d, surfaces %d, triangles %d" % [meshes.size(), surfaces, tris])
	holder.remove_child(probe)
	probe.free()

	print("\n== touched nodes")
	for path in ["World", "Units", "HUD"]:
		var n := main.get_node_or_null(path)
		if n != null:
			print("%s: %d descendants" % [path, n.find_children("*", "", true, false).size()])
	print("orphan nodes: %d" % int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))


## Calls `body` CALL_ITERS times and reports the average, plus the transient allocation: the
## peak static memory seen during the loop above the value before it.
func _measure(label: String, body: Callable) -> void:
	# warm up: the first call builds the Label's text layout, and that is not a per frame cost
	for i in 5:
		body.call()
	var mem_rest := Performance.get_monitor(Performance.MEMORY_STATIC)
	var peak := mem_rest
	var t := Time.get_ticks_usec()
	for i in CALL_ITERS:
		body.call()
		peak = maxf(peak, Performance.get_monitor(Performance.MEMORY_STATIC))
	var usec := float(Time.get_ticks_usec() - t) / CALL_ITERS
	print("%-34s %7.2f us/call   transient %+7.1f KB" % [label, usec, (peak - mem_rest) / 1024.0])


# --- render mode --------------------------------------------------------------------------


func _start_scene() -> void:
	if _scene != MAIN_SCENE:
		_start_world()
		return
	_main = load(MAIN_SCENE).instantiate()
	if not _readout:
		_main.set("show_debug", false)
	get_root().add_child(_main)
	var units := _main.get_node("Units")
	if _ground_shadows:
		for n in _main.get_node("World").get_children():
			if n is MeshInstance3D:
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _walk:
		(_main.find_child("TouchStick", true, false) as Control).call("_set_dir", Vector2(0.85, -0.15))
	var grid := _main.get_node_or_null("Grid")
	if grid != null:
		grid.visible = _grid
	# extra characters laid out on the ground so all of them are inside the ortho frustum
	var scene: PackedScene = load(CHARACTER)
	for i in _units:
		var unit: Node3D = scene.instantiate()
		var col := i % 10
		var row := i / 10
		unit.position = Vector3(-4.0 + col * 0.9, 0.0, -4.0 + row * 0.9)
		units.add_child(unit)
		if _parts > 0:
			var parts := unit.find_children("*", "MeshInstance3D", true, false)
			for k in range(_parts, parts.size()):
				(parts[k] as MeshInstance3D).visible = false
	print("scene: viewport %s, %d extra units, grid %s, readout %s, max_fps %d, parts %d" % [
		str(get_root().get_visible_rect().size), _units, str(_grid), str(_readout),
		Engine.max_fps, _parts])


## The E5 world. A run played to `--wave`, `--enemies` more on a ring inside the view, then the
## scene attached to it, so the sampled frame is a frame of a real run rather than a posed one.
func _start_world() -> void:
	var st: SimState = Bench.play_to_wave(_seed, _wave)
	if _enemies > 0:
		Bench.spawn_ring(st, _enemies, _spread)
	_main = load(_scene).instantiate()
	_main.set("autostart", false)
	_main.set("autopilot", false)
	_main.set("show_debug", _readout)
	get_root().add_child(_main)
	_main.call("attach", st)
	if not _cull:
		var off = _main.get("enemies")
		if off != null:
			off.cull = false
	print("scene: %s, viewport %s, wave %d, %d enemies, cull %s, readout %s" % [
		_scene, str(get_root().get_visible_rect().size), st.wave, st.enemies.size(),
		str(_cull), str(_readout)])


func _report_loop() -> void:
	var elapsed := float(Time.get_ticks_usec() - _sample_start_usec) / 1000000.0
	print("== headless frame loop, %d extra units" % _units)
	print("frames %d in %.3f s -> %.2f ms/frame wall, %.0f fps equivalent" % [
		_frames, elapsed, elapsed * 1000.0 / _frames, _frames / elapsed])
	print("engine TIME_PROCESS %.2f ms, TIME_PHYSICS_PROCESS %.2f ms" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	print("nodes %d, static memory %.2f MB, objects %d" % [
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_COUNT))])


## The per frame cost of `EnemyPool.sync`, which is the number T5.4's claim is about: the cull
## is only worth its test if the views it hides cost nothing. Timed through the pool's own
## entry point with the scene's live enemies, so it is the real call and not a copy of it.
func _sync_cost(pool, enemies: Array, cam: Camera3D) -> float:
	for i in 5:
		pool.sync(enemies, cam, 0.0)
	var t := Time.get_ticks_usec()
	for i in 200:
		pool.sync(enemies, cam, 0.0)
	return float(Time.get_ticks_usec() - t) / 200.0


## Visible draw sources under the scene root, grouped by top-level owner and mesh.
## A mesh surface is one colour draw call, plus one for the shadow pass when the node casts a
## shadow, plus one more per surface while a material overlay is set. It is the count the
## renderer's own monitor reports, split by who owns the nodes, so a cut can be aimed.
func _print_census() -> void:
	var groups := {}
	_census_walk(_main, _main, groups)
	var keys: Array = groups.keys()
	keys.sort_custom(func(a, b): return groups[a][0] > groups[b][0])
	var total := 0
	for k in keys:
		total += groups[k][0]
	print("census: %d draw calls counted from %d owners (monitor above is the truth)" % [total, keys.size()])
	for k in keys.slice(0, 18):
		print("census: %5d draws %5d nodes  %s" % [groups[k][0], groups[k][1], k])


func _census_walk(node: Node, root: Node, groups: Dictionary) -> void:
	if node is Node3D and not (node as Node3D).visible:
		return
	var calls := 0
	if node is MultiMeshInstance3D:
		var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null and mm.visible_instance_count != 0:
			calls = mm.mesh.get_surface_count()
			if (node as MultiMeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				calls *= 2
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var surfaces := mi.mesh.get_surface_count()
			calls = surfaces
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				calls += surfaces
			if mi.material_overlay != null:
				calls += surfaces
	if calls > 0:
		var rel := String(root.get_path_to(node)).split("/")
		var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (node as MultiMeshInstance3D).multimesh.mesh
		var what := mesh.resource_path.get_file() if mesh.resource_path != "" else mesh.get_class()
		var key := "%s  %s%s" % [rel[0], what, "  (multimesh)" if node is MultiMeshInstance3D else ""]
		if not groups.has(key):
			groups[key] = [0, 0]
		groups[key][0] += calls
		groups[key][1] += 1
	for c in node.get_children():
		_census_walk(c, root, groups)


func _report_render() -> void:
	var frames := _frames
	var elapsed := float(Time.get_ticks_usec() - _sample_start_usec) / 1000000.0
	print("== frame")
	print("frames sampled %d in %.3f s -> %.1f ms/frame wall (CPU rasteriser, not a phone)" % [
		frames, elapsed, elapsed * 1000.0 / frames])
	print("engine TIME_FPS %.1f, TIME_PROCESS %.2f ms, TIME_PHYSICS_PROCESS %.2f ms" % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
	])
	print("draw calls %d, objects %d, primitives %d, video mem %.1f MB" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
	])
	var pool = _main.get("enemies") if _main != null else null
	if pool != null:
		print("enemies %d on screen, %d off screen, %d animated, %d bars, %d views, cull %s" % [
			pool.on_screen, pool.off_screen, pool.animated, pool.bars_shown,
			pool.created_count(), str(pool.cull)])
	if pool != null and _main.get("state") != null:
		var cam: Camera3D = _main.get_node("CameraRig").camera
		var was: bool = pool.cull
		var on_us := _sync_cost(pool, _main.get("state").enemies, cam)
		pool.cull = false
		var off_us := _sync_cost(pool, _main.get("state").enemies, cam)
		pool.cull = was
		print("enemy sync per call: %.1f us with the cull, %.1f us without (%.1f us saved)" % [
			on_us, off_us, off_us - on_us])
	if _census and _main != null:
		_print_census()
	var sc = _main.get("scenery") if _main != null else null
	if sc != null:
		print("scenery %d sectors, %d in view, %d MultiMesh nodes" % [
			sc.sector_count(), sc.visible_sectors(_main.get_node("CameraRig").camera).size(),
			sc.mesh_node_count()])
	if _shot != "":
		var image := get_root().get_texture().get_image()
		image.save_png(_shot)
		print("shot: %s (%dx%d)" % [_shot, image.get_width(), image.get_height()])
	print("nodes %d, orphan nodes %d" % [
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
	])
