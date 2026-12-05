extends SceneTree
## Proves T5.3: the bake produces one surface from a multi part tower, it is reproducible
## from the source scene, the cache hands back the same mesh, and the `.res` on disk matches a
## fresh bake of the same source.
##
## The source is `StandIns.tower_bake_source`, which is the function `tools/merge_static.gd`
## bakes from: the data's own level scene when the art is there, the primitive stand-in
## otherwise. Baking the primitive here while the tool bakes the scene is how this test could
## pass on a tree the tool had already baked. It prints which source it used.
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
	print("  (level 7 bakes from %s)" % Stand.tower_source_name(def, 7))
	var source := Stand.tower_bake_source(&"archer", def, 7)
	var parts := source.find_children("*", "MeshInstance3D", true, false)
	var part_vertices := 0
	var part_box := AABB()
	var first := true
	var textured := false
	for part in parts:
		var mi := part as MeshInstance3D
		# the part's transform in the source's space, walked up the parent chain: a real level
		# scene nests its parts, so `mi.transform` alone is only right for a flat stand-in
		var xf := _relative(mi, source)
		for s in range(mi.mesh.get_surface_count()):
			var material := mi.get_surface_override_material(s)
			if material == null:
				material = mi.material_override
			if material == null:
				material = mi.mesh.surface_get_material(s)
			var std := material as StandardMaterial3D
			if std != null and std.albedo_texture != null:
				textured = true
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			part_vertices += verts.size()
			# the box from the transformed vertices, not from the transformed AABB: a rotated
			# part's AABB is conservative and would not match the merged mesh's own box
			for v in verts:
				var p: Vector3 = xf * v
				if first:
					part_box = AABB(p, Vector3.ZERO)
					first = false
				else:
					part_box = part_box.expand(p)
	_check(parts.size() >= 6, "a level 7 tower source has %d parts" % parts.size())
	var mesh_a := Merge.bake_uncached(source)
	source.free()
	var mesh_b := Merge.bake_uncached(Stand.tower_bake_source(&"archer", def, 7))
	_check(Merge.surface_count(mesh_a) == 1, "the baked level 7 tower has 1 surface (%d)" % Merge.surface_count(mesh_a))
	var arrays_a := mesh_a.surface_get_arrays(0)
	var merged_vertices := (arrays_a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	_check(merged_vertices == part_vertices, "the merge kept every vertex (%d of %d)" % [merged_vertices, part_vertices])
	_check(Merge.surface_count(mesh_b) == 1, "the second bake also has 1 surface")
	_check(Merge.mesh_signature(mesh_a) == Merge.mesh_signature(mesh_b), "two bakes of the source are identical")
	_check(mesh_a.get_aabb().is_equal_approx(part_box), "the merged box is the union of the parts' boxes")
	# the bake keeps a textured part's own texture and folds a flat part into the shared vertex
	# coloured material; which one it is depends on the source, so assert the one the source asks
	# for rather than always the flat one
	var baked_material := mesh_a.surface_get_material(0) as StandardMaterial3D
	_check(baked_material != null, "the baked surface carries a material")
	if baked_material != null:
		if textured:
			_check(baked_material.albedo_texture != null, "a textured source keeps its texture on the baked surface")
		else:
			_check(baked_material == Merge.merged_material(), "a flat source bakes to the shared vertex coloured material")
		_check(baked_material == mesh_b.surface_get_material(0), "both bakes carry the same material, so the material cache holds")

	# the cache is the bake cache: same key, same resource, no second merge
	Merge.clear_cache()
	var source_c := Stand.tower_bake_source(&"archer", def, 7)
	var cached_a := Merge.bake(source_c, "archer:7")
	var cached_b := Merge.bake(source_c, "archer:7")
	source_c.free()
	_check(cached_a == cached_b, "the bake cache returns the same ArrayMesh for one key")
	_check(Merge.surface_count(cached_a) == 1, "the cached mesh still has one surface")

	# the bake on disk, if the tool has written one, is the same mesh a fresh bake makes.
	# `assets/baked/` is build output and is gitignored, so a fresh clone has nothing to compare
	# here and the check is skipped, not passed.
	if ResourceLoader.exists("res://assets/baked/tower_archer_7.res"):
		var baked := load("res://assets/baked/tower_archer_7.res") as ArrayMesh
		_check(baked != null, "the level 7 bake on disk loads")
		if baked != null:
			_check(Merge.surface_count(baked) == 1, "the bake on disk has one surface")
			_check(Merge.mesh_signature(baked) == Merge.mesh_signature(mesh_a), "the bake on disk matches a fresh bake of the same source")
	else:
		print("  (no assets/baked/tower_archer_7.res: build output, not committed; run tools/merge_static.gd --all to get the comparison)")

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


## `node`'s transform in `root`'s space, walked up the parent chain: the same rule the merge
## uses, so a nested part's vertices land where the merged mesh put them.
func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf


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
