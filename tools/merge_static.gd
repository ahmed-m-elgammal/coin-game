extends SceneTree
## The tower bake (T5.3): merges every static mesh of a tower level into one ArrayMesh, one
## surface per material, and writes `assets/baked/tower_<id>_<level>.res`.
##
##   godot --headless --path . --script tools/merge_static.gd -- --all
##   godot --headless --path . --script tools/merge_static.gd -- --tower archer --level 7
##   godot --headless --path . --script tools/merge_static.gd -- --scene res://scenes/units/towers/archer_l7.tscn --out res://assets/baked/tower_archer_7.res
##   godot --headless --path . --script tools/merge_static.gd -- --check
##
## The source is `StandIns.tower_bake_source`: the data's own `TowerDef.level_scenes[level-1]`
## when the art has landed, and the primitive stand-in until then. That is the whole point of
## the tool: it bakes whatever the data points at, so the art drop changes the input and not
## the bake. It prints which source each bake used.
##
## `--check` bakes every tower and level twice from the same source `--all` bakes, compares the
## two signatures, and compares them against the `.res` on disk when there is one, which is the
## "reproducible from the source scene" half of T5.3. It writes nothing.
##
## Exit: 0 ok, 1 a bake or a check failed, 2 bad arguments.

const OUT_DIR := "res://assets/baked"

var _all := false
var _check := false
var _tower := &""
var _level := 0
var _scene := ""
var _out := ""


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
			"--all":
				_all = true
			"--check":
				_check = true
			"--tower":
				_tower = StringName(value)
			"--level":
				_level = int(value)
			"--scene":
				_scene = value
			"--out":
				_out = value
		i += 1
	if _check:
		quit(0 if _run_check() else 1)
		return
	if _scene != "":
		if _out == "":
			printerr("merge_static: --scene needs --out")
			quit(2)
			return
		quit(0 if _bake_scene(_scene, _out) else 1)
		return
	if _tower != &"":
		quit(0 if _bake_tower(_tower, maxi(_level, 1)) else 1)
		return
	if _all:
		quit(0 if _bake_all() else 1)
		return
	printerr("merge_static: give --all, --tower <id> --level <n>, --scene <path> --out <path>, or --check")
	quit(2)


func _bake_all() -> bool:
	var reg: DataRegistry = Sim.catalog()
	var ok := true
	var written := 0
	for id in reg.ids("towers"):
		var def: TowerDef = reg.towers[id]
		for level in range(1, def.max_levels + 1):
			var out := "%s/tower_%s_%d.res" % [OUT_DIR, String(id).to_snake_case(), level]
			if not _bake_tower(id, level, out):
				ok = false
			else:
				written += 1
	print("merge_static: %d baked meshes, RESULT: %s" % [written, "PASS" if ok else "FAIL"])
	return ok


func _bake_tower(tower_id: StringName, level: int, out := "") -> bool:
	var reg: DataRegistry = Sim.catalog()
	var def: TowerDef = reg.towers.get(tower_id)
	if def == null:
		printerr("merge_static: no TowerDef \"%s\"" % tower_id)
		return false
	if out == "":
		out = "%s/tower_%s_%d.res" % [OUT_DIR, String(tower_id).to_snake_case(), level]
	var source_name := StandIns.tower_source_name(def, level)
	var root := StandIns.tower_bake_source(tower_id, def, level)
	var mesh := MergeStatic.bake_uncached(root)
	var surfaces := MergeStatic.surface_count(mesh)
	root.free()
	if surfaces != 1:
		printerr("merge_static: %s level %d baked %d surfaces, expected 1" % [tower_id, level, surfaces])
		return false
	var err := ResourceSaver.save(mesh, out)
	if err != OK:
		printerr("merge_static: could not write %s (error %d)" % [out, err])
		return false
	print("merge_static: %s level %d from %s -> %s  %s" % [tower_id, level, source_name, out, MergeStatic.mesh_signature(mesh)])
	return true


func _bake_scene(path: String, out: String) -> bool:
	if not ResourceLoader.exists(path):
		printerr("merge_static: no scene at %s" % path)
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		printerr("merge_static: %s is not a PackedScene" % path)
		return false
	var root := packed.instantiate() as Node3D
	if root == null:
		printerr("merge_static: %s does not instantiate to a Node3D" % path)
		return false
	var mesh := MergeStatic.bake_uncached(root)
	var surfaces := MergeStatic.surface_count(mesh)
	root.free()
	if surfaces != 1:
		printerr("merge_static: %s baked %d surfaces, expected 1" % [path, surfaces])
		return false
	var err := ResourceSaver.save(mesh, out)
	if err != OK:
		printerr("merge_static: could not write %s (error %d)" % [out, err])
		return false
	print("merge_static: %s -> %s  %s" % [path, out, MergeStatic.mesh_signature(mesh)])
	return true


## Every tower and level, baked twice from its source, compared. A bake that depends on a
## dictionary's iteration order or on a float that drifts would fail here.
func _run_check() -> bool:
	var reg: DataRegistry = Sim.catalog()
	var checks := 0
	var bad := 0
	var from_scene := 0
	var compared := 0
	for id in reg.ids("towers"):
		var def: TowerDef = reg.towers[id]
		for level in range(1, def.max_levels + 1):
			# the same source `--all` writes: the level scene when the data names one, else the
			# primitive. Checking the stand-in twice would prove nothing about the file on disk.
			var source_a := StandIns.tower_bake_source(id, def, level)
			var a := MergeStatic.bake_uncached(source_a)
			source_a.free()
			var source_b := StandIns.tower_bake_source(id, def, level)
			var b := MergeStatic.bake_uncached(source_b)
			source_b.free()
			checks += 1
			if StandIns.tower_source_name(def, level).begins_with("res://"):
				from_scene += 1
			if MergeStatic.mesh_signature(a) != MergeStatic.mesh_signature(b):
				bad += 1
				printerr("merge_static: %s level %d is not reproducible from %s" % [id, level, StandIns.tower_source_name(def, level)])
			if MergeStatic.surface_count(a) != 1:
				bad += 1
				printerr("merge_static: %s level %d has %d surfaces" % [id, level, MergeStatic.surface_count(a)])
			# and the file on disk, when it is there, is that bake. `assets/baked/` is build
			# output and is not committed, so a fresh clone has nothing to compare.
			var out := "%s/tower_%s_%d.res" % [OUT_DIR, String(id).to_snake_case(), level]
			if ResourceLoader.exists(out):
				var on_disk := load(out) as ArrayMesh
				compared += 1
				if on_disk == null:
					bad += 1
					printerr("merge_static: %s does not load" % out)
				elif MergeStatic.mesh_signature(on_disk) != MergeStatic.mesh_signature(a):
					bad += 1
					printerr("merge_static: %s is stale against a fresh bake of %s; run --all" % [out, StandIns.tower_source_name(def, level)])
	print("merge_static: %d bakes checked (%d from a level scene), %d compared against the files on disk, %d problems, RESULT: %s" % [checks, from_scene, compared, bad, "PASS" if bad == 0 else "FAIL"])
	return bad == 0
