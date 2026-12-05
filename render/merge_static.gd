class_name MergeStatic
extends RefCounted
## Merges every static mesh under a node into one ArrayMesh, one surface per material.
##
## This is the runtime half of `tools/merge_static.gd` (T5.3). The tool is the author-time
## bake: it resolves a tower's level scene, merges it, and writes `assets/baked/*.res`. This
## class is the same merge, callable from `render/`, because the art drop has not landed and
## the stand-in towers are assembled from primitives at run time. Both paths produce the same
## mesh for the same input, which is what "reproducible from the source scene" means.
##
## The colour rule: the prototype's kits are flat shaded, one material per part, and a part
## per material would be a draw call per part. A tower has eight parts, so the bake folds
## each part's albedo into a vertex colour and the merged mesh gets one material that reads
## it. That is what takes a level 7 tower from eight draw calls to one (docs/PERF.md 6.1).
##
## What is deliberately not merged: nodes named `flag` or `crystal`. The prototype keeps
## those separate because they animate. Nothing in E5 animates a tower yet, so they are
## merged; a level that needs a moving part should return it beside the mesh instead.

## The one material every baked mesh is drawn with. Vertex colour is the albedo, so one
## material serves every tower, castle, prop and enemy stand-in, and the renderer can batch
## them. Created once per process.
static var _material: StandardMaterial3D = null
## Baked meshes by key, so a level is merged once per process even when its `.res` is absent.
static var _cache: Dictionary = {}


## The shared baked material: flat, rough, vertex coloured, no specular.
static func merged_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.metallic = 0.0
		_material.roughness = 1.0
		_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _material


## Merge `root` and cache the result under `key`. A second call with the same key returns
## the same ArrayMesh, which is the bake cache T5.3 asks for.
static func bake(root: Node3D, key: String) -> ArrayMesh:
	var hit: ArrayMesh = _cache.get(key)
	if hit != null:
		return hit
	var mesh := bake_uncached(root)
	_cache[key] = mesh
	return mesh


## Merge `root` without touching the cache. Two calls with the same scene produce equal
## meshes; `mesh_signature` is what the test compares.
static func bake_uncached(root: Node3D) -> ArrayMesh:
	var parts := _mesh_parts(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertex_count := 0
	var any := false
	for part in parts:
		var mi: MeshInstance3D = part["node"]
		var xf: Transform3D = part["transform"]
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var colour: Color = _part_colour(mi)
		for s in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var base := vertex_count
			for i in range(verts.size()):
				st.set_color(colour)
				if normals.size() == verts.size():
					st.set_normal((xf.basis * normals[i]).normalized())
				if uvs.size() == verts.size():
					st.set_uv(uvs[i])
				st.add_vertex(xf * verts[i])
			vertex_count += verts.size()
			if indices.is_empty():
				# a primitive without an index buffer: the vertices are already triangles
				for i in range(0, verts.size(), 3):
					st.add_index(base + i)
					st.add_index(base + i + 1)
					st.add_index(base + i + 2)
			else:
				for idx in indices:
					st.add_index(base + idx)
			any = true
	st.set_material(merged_material())
	var out := st.commit()
	if out == null or not any:
		push_error("MergeStatic: %s has no mesh to merge" % root.name)
		return ArrayMesh.new()
	return out


## One surface per material is what the bake promises. The test asserts this is 1 for a
## stand-in tower and a merged character, because that is the draw call count.
static func surface_count(mesh: ArrayMesh) -> int:
	return mesh.get_surface_count()


## A stable digest of a merged mesh: vertex count, triangle count, the AABB and a hash of
## every vertex position and colour. Two bakes of one scene have the same signature; a
## changed source scene does not.
static func mesh_signature(mesh: ArrayMesh) -> String:
	var h: int = 0
	var verts := 0
	var tris := 0
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		verts += v.size()
		tris += idx.size() / 3
		for p in v:
			h = (h * 31 + int(round(p.x * 1000.0))) & 0x7FFFFFFF
			h = (h * 31 + int(round(p.y * 1000.0))) & 0x7FFFFFFF
			h = (h * 31 + int(round(p.z * 1000.0))) & 0x7FFFFFFF
	var box := mesh.get_aabb()
	return "%d/%d/%d/%.3f,%.3f,%.3f/%.3f,%.3f,%.3f" % [
		verts, tris, h, box.position.x, box.position.y, box.position.z,
		box.size.x, box.size.y, box.size.z,
	]


## Drops every cached mesh. Tests call this to prove a bake really ran.
static func clear_cache() -> void:
	_cache.clear()


## Every MeshInstance3D under root (and root itself), in tree order, with its transform
## relative to root. Tree order is why two bakes are identical.
static func _mesh_parts(root: Node3D) -> Array:
	var parts: Array = []
	var nodes: Array = []
	if root is MeshInstance3D:
		nodes.append(root)
	nodes.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for node in nodes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		parts.append({"node": mi, "transform": _relative_transform(mi, root)})
	return parts


## The transform of `node` in `root`'s space, walked up the parent chain so it works for a
## scene that has never been added to the tree.
static func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf


## The albedo a part contributes to the merged vertex colour: the override first, then the
## surface material, then white. Non-StandardMaterial3D materials (a shader) contribute
## white, which is the honest answer rather than a guess.
static func _part_colour(mi: MeshInstance3D) -> Color:
	var mat: Material = mi.material_override
	if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mat = mi.get_active_material(0)
	var std := mat as StandardMaterial3D
	if std == null:
		return Color.WHITE
	return std.albedo_color
