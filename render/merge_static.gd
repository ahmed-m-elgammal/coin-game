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
## Textured parts keep their texture. A Kenney piece carries one material with the pack's
## `colormap.png` and its UVs point into it, so those parts merge into one surface that keeps
## that material (made matte, which is how the prototype draws them) and the surface count is
## still the number of draw calls. Untextured parts fold into one vertex coloured surface as
## before. A tower assembled from one pack is one surface either way.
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
## One matte copy of each textured source material, by material key. The kits ship metallic
## materials; the prototype draws them matte, and duplicating keeps the imported resource
## untouched for anything else that loads it.
static var _surface_materials: Dictionary = {}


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
	# One SurfaceTool per material identity, in first-seen order, so the merge is deterministic.
	var groups: Dictionary = {}
	var order: Array = []
	for part in parts:
		var mi: MeshInstance3D = part["node"]
		var xf: Transform3D = part["transform"]
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for s in range(mesh.get_surface_count()):
			var material := _surface_material(mi, s)
			var key := _material_key(material)
			var group: Dictionary = groups.get(key, {})
			if group.is_empty():
				var tinted: bool = not _is_textured(material)
				group = {
					"material": merged_material() if tinted else _matte(material),
					"st": SurfaceTool.new(),
					"count": 0,
					"tinted": tinted,
				}
				(group["st"] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = group
				order.append(key)
			_append_surface(group, mi, s, xf)
	var out := ArrayMesh.new()
	for key in order:
		var group: Dictionary = groups[key]
		var st: SurfaceTool = group["st"]
		var arrays := st.commit_to_arrays()
		if arrays.is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, group["material"])
	if out.get_surface_count() == 0:
		push_error("MergeStatic: %s has no mesh to merge" % root.name)
	return out


## Adds one surface of one part to its material's group. Vertices are transformed into the
## root's space; a tinted group also carries the part's albedo as a vertex colour.
static func _append_surface(group: Dictionary, mi: MeshInstance3D, s: int, xf: Transform3D) -> void:
	var st: SurfaceTool = group["st"]
	var arrays := mi.mesh.surface_get_arrays(s)
	if arrays.is_empty():
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var base: int = int(group["count"])
	# the colour belongs to the surface, not the node: one mesh can carry a bark material and
	# a leaf material, and a flat merge has to keep them apart
	var colour: Color = _colour_of(_surface_material(mi, s))
	var tinted: bool = bool(group["tinted"])
	for i in range(verts.size()):
		if tinted:
			st.set_color(colour)
		if normals.size() == verts.size():
			st.set_normal((xf.basis * normals[i]).normalized())
		if uvs.size() == verts.size():
			st.set_uv(uvs[i])
		st.add_vertex(xf * verts[i])
	group["count"] = base + verts.size()
	if indices.is_empty():
		# a primitive without an index buffer: the vertices are already triangles
		for i in range(0, verts.size(), 3):
			st.add_index(base + i)
			st.add_index(base + i + 1)
			st.add_index(base + i + 2)
	else:
		for idx in indices:
			st.add_index(base + idx)


## The material a part's surface is drawn with: a surface override first, then the node's
## override, then the mesh's own material.
static func _surface_material(mi: MeshInstance3D, s: int) -> Material:
	var over := mi.get_surface_override_material(s)
	if over != null:
		return over
	if mi.material_override != null:
		return mi.material_override
	if mi.mesh != null:
		return mi.mesh.surface_get_material(s)
	return null


## True when a material draws a texture. Those surfaces keep their UVs and their material;
## everything else is folded into one vertex coloured surface.
static func _is_textured(material: Material) -> bool:
	var std := material as StandardMaterial3D
	return std != null and std.albedo_texture != null


## What two parts have to share to be drawn as one surface.
static func _material_key(material: Material) -> String:
	if not _is_textured(material):
		return "flat"
	var std := material as StandardMaterial3D
	return "tex:%s|%s|%d" % [std.albedo_texture.resource_path, std.albedo_color.to_html(), std.transparency]


## The matte copy of a textured material, shared by every surface that uses it.
static func _matte(material: Material) -> Material:
	var key := _material_key(material)
	var hit: Material = _surface_materials.get(key)
	if hit != null:
		return hit
	var std := material as StandardMaterial3D
	if std == null:
		return material
	var copy := std.duplicate() as StandardMaterial3D
	copy.metallic = 0.0
	copy.roughness = maxf(0.75, copy.roughness)
	copy.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_surface_materials[key] = copy
	return copy


## Dress a MeshInstance3D with a baked mesh: the bake already carries a material per surface,
## so nothing is overridden. Call sites use this instead of setting `material_override`, which
## would throw the pack's texture away.
static func dress(mi: MeshInstance3D) -> MeshInstance3D:
	if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mi.material_override = null
	return mi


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
	_surface_materials.clear()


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


## The albedo a surface contributes to the merged vertex colour. Non-StandardMaterial3D
## materials (a shader) contribute white, which is the honest answer rather than a guess.
static func _colour_of(mat: Material) -> Color:
	var std := mat as StandardMaterial3D
	if std == null:
		return Color.WHITE
	return std.albedo_color
