extends SceneTree
## A close-up of the build plots and the coins, drawn by the game's own `StandIns`, for the
## before and after of the in-run pass. A bench like `tools/world_shot.gd`: it draws the real
## meshes and the real materials, and the sim is not involved.
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##       --resolution 1280x720 --script tools/pad_closeup.gd -- --shot /tmp/pads.png
##
## The four plots are: unpaid, half paid, fully paid, and one the player can afford.

const DROPS := 6
const CAPTURE_FRAME := 12

var _shot := "/tmp/pads.png"
var _frames := 0
var _coins: Coins = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--shot" and i + 1 < args.size():
			_shot = args[i + 1]
			i += 1
		i += 1

	var bench := Node3D.new()
	bench.name = "Bench"
	get_root().add_child(bench)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.184314, 0.372549, 0.164706, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.87451, 0.945098, 1.0, 1.0)
	env.ambient_light_energy = 0.25
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	bench.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.945098, 0.839216, 1.0)
	sun.light_energy = 0.62
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 40.0
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-40.0), 0.0)
	bench.add_child(sun)

	var cam := Camera3D.new()
	cam.fov = 32.0
	bench.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 5.4, 5.0), Vector3(0.0, 0.0, 0.5), Vector3.UP)

	bench.add_child(StandIns.ground(30.0, 12.0, 12.0))

	var plots := [
		{"x": -2.25, "frac": 0.0, "affordable": false},
		{"x": -0.75, "frac": 0.5, "affordable": false},
		{"x": 0.75, "frac": 1.0, "affordable": false},
		{"x": 2.25, "frac": 0.0, "affordable": true},
	]
	for plot in plots:
		var node := StandIns.pad()
		node.position = Vector3(plot["x"], 0.0, 0.6)
		bench.add_child(node)
		var frac: float = plot["frac"]
		var fill := node.get_node_or_null("Fill") as MeshInstance3D
		if fill != null:
			fill.visible = frac > 0.0
			fill.scale = Vector3(1.0, 1.0, maxf(frac, 0.001))
		var frame := node.get_node_or_null("Frame") as MeshInstance3D
		if frame != null:
			frame.material_override = StandIns.pad_frame_material(plot["affordable"])

	_coins = Coins.new()
	bench.add_child(_coins)
	_coins.setup(null)
	var drops: Array = []
	for n in range(DROPS):
		drops.append({
			"id": n + 1,
			"x": -2.4 + 0.42 * float(n),
			"y": -1.5 - 0.25 * float(n % 2),
			"z": 0.0,
			# the last two have just landed, so the sheet shows the tumble as well as the rest
			"age": 2.0 if n < DROPS - 2 else 0.1 + 0.2 * float(n - (DROPS - 2)),
		})
	_coins.sync(drops, [], null, 0.9)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == CAPTURE_FRAME:
		_capture()
	return false


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var err := img.save_png(_shot)
	if err != OK:
		printerr("pad_closeup: could not write %s (error %d)" % [_shot, err])
		quit(2)
		return
	print("pad_closeup: %s %dx%d" % [_shot, img.get_width(), img.get_height()])
	quit(0)
