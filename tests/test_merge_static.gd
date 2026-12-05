extends SceneTree
## Proves T5.3: the bake produces one surface from a multi part tower, it is reproducible
## from the source scene, the cache hands back the same mesh, and the committed `.res` matches
## a fresh bake of the same source.
##
##   godot --headless --script tests/test_merge_static.gd
##
## Exit: 0 pass, 1 failure.

const Merge = preload("res://render/merge_static.gd")
const Stand = preload("res://render/stand_ins.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	var reg: DataRegistry = Sim.catalog()
	var def: TowerDef = reg.towers.get(&"archer")
	_check(def != null, "archer TowerDef loads")
	if def == null:
		_finish()
		return

	# the source really is several parts, or the merge proves nothing
	var source := Stand.tower_source(&"archer", def, 7)
	var parts := source.find_children("*", "MeshInstance3D", true, false)
	var part_vertices := 0
	var part_box := AABB()
	var first := true
	for part in parts:
		var mi := part as MeshInstance3D
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		part_vertices += verts.size()
		# the box from the transformed vertices, not from the transformed AABB: a rotated
		# part's AABB is conservative and would not match the merged mesh's own box
		for v in verts:
			var p: Vector3 = mi.transform * v
			if first:
				part_box = AABB(p, Vector3.ZERO)
				first = false
			else:
				part_box = part_box.expand(p)
	_check(parts.size() >= 6, "a level 7 tower source has %d parts" % parts.size())
	var mesh_a := Merge.bake_uncached(source)
	source.free()
	var mesh_b := Merge.bake_uncached(Stand.tower_source(&"archer", def, 7))
	_check(Merge.surface_count(mesh_a) == 1, "the baked level 7 tower has 1 surface, not %d" % Merge.surface_count(mesh_a))
	var arrays_a := mesh_a.surface_get_arrays(0)
	var merged_vertices := (arrays_a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	_check(merged_vertices == part_vertices, "the merge kept every vertex (%d of %d)" % [merged_vertices, part_vertices])
	_check(Merge.surface_count(mesh_b) == 1, "the second bake also has 1 surface")
	_check(Merge.mesh_signature(mesh_a) == Merge.mesh_signature(mesh_b), "two bakes of the source are identical")
	_check(mesh_a.get_aabb().is_equal_approx(part_box), "the merged box is the union of the parts' boxes")
	_check(mesh_a.surface_get_material(0) == Merge.merged_material(), "the baked surface carries the one shared material")

	# the cache is the bake cache: same key, same resource, no second merge
	Merge.clear_cache()
	var source_c := Stand.tower_source(&"archer", def, 7)
	var cached_a := Merge.bake(source_c, "archer:7")
	var cached_b := Merge.bake(source_c, "archer:7")
	source_c.free()
	_check(cached_a == cached_b, "the bake cache returns the same ArrayMesh for one key")
	_check(Merge.surface_count(cached_a) == 1, "the cached mesh still has one surface")

	# the committed bake, if it is there, is the same mesh a fresh bake makes
	if ResourceLoader.exists("res://assets/baked/tower_archer_7.res"):
		var baked := load("res://assets/baked/tower_archer_7.res") as ArrayMesh
		_check(baked != null, "the committed level 7 bake loads")
		if baked != null:
			_check(Merge.surface_count(baked) == 1, "the committed bake has one surface")
			_check(Merge.mesh_signature(baked) == Merge.mesh_signature(mesh_a), "the committed bake matches a fresh bake of the source")
	else:
		print("  (assets/baked/tower_archer_7.res is not committed; run tools/merge_static.gd --all)")

	# every level of every tower is one surface, not just level 7
	var all_ok := true
	for id in reg.ids("towers"):
		var tower: TowerDef = reg.towers[id]
		for level in range(1, tower.max_levels + 1):
			var m := Stand.tower_mesh(id, tower, level)
			if Merge.surface_count(m) != 1:
				all_ok = false
				printerr("  %s level %d has %d surfaces" % [id, level, Merge.surface_count(m)])
	_check(all_ok, "every tower level bakes to one surface")

	# a level 7 tower is drawn as one MeshInstance3D with one surface: one draw call plus its
	# shadow pass, against the 14 a seven part character costs
	var node := Stand.tower(&"archer", def, 7)
	_check(node is MeshInstance3D, "a tower is one MeshInstance3D")
	_check((node as MeshInstance3D).mesh.get_surface_count() == 1, "the drawn tower mesh has one surface")
	node.free()

	_finish()


func _check(condition: bool, what: String) -> void:
	checks += 1
	if condition:
		print("  ok   %s" % what)
	else:
		failures += 1
		printerr("  FAIL %s" % what)


func _finish() -> void:
	print("test_merge_static: %d checks, %d failures" % [checks, failures])
	print("test_merge_static: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
