extends SceneTree
## Renders every unit that has a mesh to a 512x512 transparent PNG, for the icon pass: the
## icon should be the model the player sees, not a symbol that stands for it.
##
##   xvfb-run -a -s "-screen 0 700x700x24" godot --rendering-driver opengl3 \
##       --path . --script tools/icon_render.gd -- --out /tmp/silh/raw
##
## The camera is orthographic and framed from the model's own AABB, three quarters front, so
## every icon has the same weight whatever the model's size. Lighting is one key light plus
## flat ambient: the tone steps in post come from that shading.

const UNITS := {
	"heroes/hero_alchemist": "res://assets/models/heroes/hero_alchemist.glb",
	"heroes/hero_bannerlord": "res://assets/models/heroes/hero_bannerlord.glb",
	"heroes/hero_falconer": "res://assets/models/heroes/hero_falconer.glb",
	"heroes/hero_rogue": "res://assets/models/heroes/hero_rogue.glb",
	"heroes/hero_warden": "res://assets/models/heroes/hero_warden.glb",
	"heroes/hero_necromancer": "res://scenes/units/heroes/hero_necromancer.tscn",
	"heroes/hero_tinker": "res://scenes/units/heroes/hero_tinker.tscn",
	"heroes/hero_ranger": "res://scenes/units/heroes/hero_ranger.tscn",
	"enemies/enemy_bat": "res://assets/models/quaternius/monsters/bat.glb",
	"enemies/enemy_warrior": "res://assets/models/kaykit/skeletons/Skeleton_Warrior.glb",
	"enemies/enemy_minion": "res://assets/models/kaykit/skeletons/Skeleton_Minion.glb",
	"enemies/enemy_mage": "res://assets/models/kaykit/skeletons/Skeleton_Mage.glb",
	# the eight Quaternius bodies: the scene, not the file, so the icon is the unit the data names
	"enemies/enemy_shieldbearer": "res://scenes/units/enemies/enemy_shieldbearer.tscn",
	"enemies/enemy_golem": "res://scenes/units/enemies/enemy_golem.tscn",
	"enemies/enemy_necromancer": "res://scenes/units/enemies/enemy_necromancer.tscn",
	"enemies/enemy_harpy": "res://scenes/units/enemies/enemy_harpy.tscn",
	"enemies/enemy_burrower": "res://scenes/units/enemies/enemy_burrower.tscn",
	"enemies/enemy_sapper": "res://scenes/units/enemies/enemy_sapper.tscn",
	"enemies/enemy_hexer": "res://scenes/units/enemies/enemy_hexer.tscn",
	"enemies/enemy_leech": "res://scenes/units/enemies/enemy_leech.tscn",
}

const SIZE := 512

var _out := "/tmp/silh/raw"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--out":
			_out = args[i + 1]
			i += 1
		i += 1
	DirAccess.make_dir_recursive_absolute(_out)

	for id in UNITS:
		await _render(id, UNITS[id])
	quit(0)


func _render(id: String, path: String) -> void:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		print("MISSING ", id, " ", path)
		return
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	get_root().add_child(view)

	var stage := Node3D.new()
	view.add_child(stage)
	var unit := packed.instantiate()
	stage.add_child(unit)
	# the model's meshes only have a world transform once they are in the tree
	await process_frame
	await process_frame

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.57, 0.62)
	e.ambient_light_energy = 1.0
	env.environment = e
	stage.add_child(env)

	var key := DirectionalLight3D.new()
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-38.0, -34.0, 0.0)
	stage.add_child(key)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(cam)

	# the model's own box, in its own space, so a big knight and a small bat frame the same
	var box := AABB()
	var first := true
	for mi in _meshes(unit):
		var b: AABB = mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		print("NO MESH ", id)
		view.queue_free()
		return

	var center := box.get_center()
	var radius: float = maxf(maxf(box.size.x, box.size.y), box.size.z)
	cam.size = radius * 1.28
	var dir := Vector3(0.62, 0.30, 1.0).normalized()
	cam.position = center + dir * radius * 3.0
	cam.look_at(center, Vector3.UP)
	cam.near = 0.01
	cam.far = radius * 8.0 + 10.0

	for _f in range(4):
		await process_frame

	var img := view.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out + "/" + id.get_base_dir())
	var dst := _out + "/" + id + ".png"
	img.save_png(dst)
	var used := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			if img.get_pixel(x, y).a > 0.4:
				used += 1
	print("RENDER ", id, " box ", box.size, " size ", cam.size, " px ", used)
	view.queue_free()
	await process_frame


func _meshes(node: Node) -> Array:
	var out := []
	for c in node.get_children():
		if c is MeshInstance3D:
			out.append(c)
		out.append_array(_meshes(c))
	return out
