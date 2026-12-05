extends SceneTree
## Lines models up in a grid and captures them, for judging a cast against itself.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 \
##       --resolution 1600x900 --script tools/cast_lineup.gd -- --list /tmp/cast.json --shot /tmp/cast.png
##
## The list is JSON: [{"name": "Orc", "path": "res://...", "scale": 0.6}, ...]. Each model
## stands in its own cell, facing the camera, with its name over its head. `scale` is applied
## to the model node, so a list can normalise heights or show the game's own scale.

const CELL_X := 2.3
const CAPTURE_FRAME := 16

var _shot := "/tmp/cast.png"
var _list := ""
var _frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--shot" and i + 1 < args.size():
			_shot = args[i + 1]
			i += 1
		elif args[i] == "--list" and i + 1 < args.size():
			_list = args[i + 1]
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
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(-35.0), 0.0)
	bench.add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.85, 0.76, 0.53)
	ground.material_override = gmat
	bench.add_child(ground)

	var entries: Array = []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_list))
	if parsed is Array:
		entries = parsed

	var n := entries.size()
	for idx in range(n):
		var e: Dictionary = entries[idx]
		var packed := load(String(e["path"])) as PackedScene
		if packed == null:
			printerr("cast_lineup: cannot load %s" % e["path"])
			continue
		var node := packed.instantiate() as Node3D
		node.scale = Vector3.ONE * float(e.get("scale", 1.0))
		node.position = Vector3((float(idx) - float(n - 1) * 0.5) * CELL_X, 0.0, 0.0)
		bench.add_child(node)
		print("cast_lineup: %-18s height %.3f  width %.3f" % [
			String(e.get("name", "?")), _height(node), _width(node)])

	var aspect: float = float(get_root().size.x) / float(get_root().size.y)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(float(n) * CELL_X / aspect * 1.06, 2.6)
	bench.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.05, 14.0), Vector3(0.0, 1.05, 0.0), Vector3.UP)
	print("cast_lineup: %d models, ortho %.2f" % [n, cam.size])


## The model's box on screen, from the meshes under it: what the eye sees, not what the file
## says.
static func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb: AABB = mi.global_transform * mi.get_aabb()
		box = aabb if first else box.merge(aabb)
		first = false
	return box


static func _height(node: Node3D) -> float:
	var box := _bounds(node)
	return box.size.y if box.size.y > 0.0 else 0.0


static func _width(node: Node3D) -> float:
	var box := _bounds(node)
	return box.size.x if box.size.x > 0.0 else 0.0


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
		printerr("cast_lineup: could not write %s (error %d)" % [_shot, err])
		quit(2)
		return
	print("cast_lineup: %s %dx%d" % [_shot, img.get_width(), img.get_height()])
	quit(0)
