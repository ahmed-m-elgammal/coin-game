class_name MergeSkinned
extends RefCounted
## Merges a character's skinned mesh parts into one mesh per material (T5.3, docs/PERF.md 6.1).
##
## This is the character half of `MergeStatic`. The static bake cannot touch a skinned part:
## its vertices live in skin space and its pose comes from bones, so the geometry has to keep
## its bone indices and weights and the merged node has to keep the skeleton and the skin.
##
## Why it matters: the KayKit rigs ship a character as nine or ten separate mesh parts on one
## skeleton and one material, and each part is a draw call in the colour pass and another in
## the shadow pass. The bat from the Quaternius pack is worse: 101 primitives, 202 draw calls
## for one bat. Merging by material takes a skeleton to two surfaces and a bat to two.
##
## What makes the merge safe: every part of one character comes from one glTF file, so the
## parts share one `Skin` resource, one `Skeleton3D` and one bone order. The vertex positions
## are already in that skin's bind space, so they can be concatenated as they are, with the
## bone indices pointing into the same skeleton. A part that does not share the skin, or that
## is not skinned at all (a helmet on a `BoneAttachment3D`), is left alone.
##
## The bake runs once per source scene and is cached, because a bat has 101 surfaces to walk
## and a pool builds many bats. `apply` is the per-instance half: it swaps the cached mesh in
## and drops the original parts.

## One entry per source scene: {"mesh": ArrayMesh, "skin": Skin, "ok": bool}.
static var _cache: Dictionary = {}


## Merges `root`'s skinned parts in place. Returns true when it merged anything, false when
## the scene has nothing to merge and the caller should leave it as it is.
##
## `weapons` are [scene path, bone name] pairs to hang in the character's hands before the
## bake, so a sword rides the merged mesh instead of being a second draw call per enemy.
static func apply(root: Node3D, key: String, weapons: Array = []) -> bool:
	if root == null:
		return false
	var entry: Dictionary = _cache.get(key, {})
	if entry.is_empty():
		_attach_weapons(root, weapons)
		entry = _bake(root)
		_cache[key] = entry
	if not bool(entry.get("ok", false)):
		return false
	var skeleton := _skeleton_of(root)
	if skeleton == null:
		return false
	# the parts to drop are the ones that were there before the merge: the merged node is
	# itself a skinned MeshInstance3D, so asking again after adding it would drop it too
	var original := _skinned_parts(root)
	var merged := MeshInstance3D.new()
	merged.name = "Merged"
	merged.mesh = entry["mesh"]
	merged.skin = entry["skin"]
	merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.add_child(merged)
	# the merged node hangs off the skeleton, so the skinning path is its own parent
	merged.skeleton = merged.get_path_to(skeleton)
	for part in original:
		var parent: Node = part.get_parent()
		if parent != null:
			parent.remove_child(part)
		part.queue_free()
	# the weapons were folded into the merged mesh weighted to their hand bone
	for node in root.find_children("*", "BoneAttachment3D", true, false):
		var holder: Node = node.get_parent()
		if holder != null:
			holder.remove_child(node)
		node.queue_free()
	return true


## Hangs a weapon in each named hand. The KayKit rigs ship `handslot` bones for exactly this,
## and a weapon attached with no offset can be baked into the skinned mesh: see `_bake`.
static func _attach_weapons(root: Node3D, weapons: Array) -> void:
	if weapons.is_empty():
		return
	var skeleton := _skeleton_of(root)
	if skeleton == null:
		return
	for row in weapons:
		var path: String = str(row[0])
		var bone_name: StringName = StringName(str(row[1]))
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			push_warning("MergeSkinned: %s has no bone %s" % [root.name, bone_name])
			continue
		if not ResourceLoader.exists(path):
			push_warning("MergeSkinned: no weapon at %s" % path)
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var weapon := packed.instantiate() as Node3D
		if weapon == null:
			continue
		var holder := BoneAttachment3D.new()
		holder.name = String(bone_name).replace(".", "_").capitalize()
		holder.bone_name = bone_name
		skeleton.add_child(holder)
		holder.add_child(weapon)


## Drops the cached bakes. Tests use it to prove a merge really ran.
static func clear_cache() -> void:
	_cache.clear()


## How many surfaces a merged character draws with, or -1 when it was not merged. This is the
## number of draw calls per character in the colour pass, so the perf report reads it.
static func surface_count(key: String) -> int:
	var entry: Dictionary = _cache.get(key, {})
	if not bool(entry.get("ok", false)):
		return -1
	var mesh: ArrayMesh = entry["mesh"]
	return mesh.get_surface_count() if mesh != null else -1


## The bake: every skinned part under `root` whose skin is the first part's skin, grouped by
## material, concatenated into one surface per material.
static func _bake(root: Node3D) -> Dictionary:
	var parts := _skinned_parts(root)
	_collapse = _only_plain_flat(root, parts)
	# the bat is one skinned body plus eyes on a bone attachment, so a single skinned part is
	# still worth merging: the alternative is 101 draw calls for one bat
	var attachments := _attachment_meshes(root)
	if parts.is_empty() or parts.size() + attachments.size() < 2:
		return {"ok": false}
	var skin: Skin = parts[0].skin
	var groups: Dictionary = {}
	var order: Array = []
	for part in parts:
		if not _same_rig(part.skin, skin):
			# a second rig means a second bind space: merging would bend the model
			return {"ok": false}
		var mesh: Mesh = part.mesh
		if mesh == null:
			continue
		for s in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var material: Material = part.get_surface_override_material(s)
			if material == null:
				material = mesh.surface_get_material(s)
			var key := _material_key(material)
			var group: Dictionary = groups.get(key, {})
			if group.is_empty():
				group = _new_group(material)
				groups[key] = group
				order.append(key)
			_append(group, arrays, Transform3D.IDENTITY, -1, _vertex_colour(material), material)
	# the weapons: a static mesh under a BoneAttachment3D with no offset of its own rides the
	# hand bone, so it is baked in weighted entirely to that bone instead of drawn apart
	var skeleton := _skeleton_of(root)
	if skeleton != null:
		for row in attachments:
			var holder: BoneAttachment3D = row["holder"]
			var bone: int = row["bone"]
			# a BoneAttachment3D takes the bone's global pose as its own transform, so the
			# mesh sits at bone_pose * its own offset. Weighting it to that bone makes the
			# renderer apply bone_pose * bind_pose, so the offset that has to be undone is the
			# bind pose, not the rest pose: baking `rest * offset` moved the bat's eyes off
			# its head, because bind_pose * rest is not the identity on this rig.
			var bind := skeleton.get_bone_global_rest(bone)
			if bone < skin.get_bind_count():
				bind = skin.get_bind_pose(bone).affine_inverse()
			for child in [row["mesh"]]:
				var mi := child as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				var xf: Transform3D = bind * _relative_transform(mi, holder)
				for s in range(mi.mesh.get_surface_count()):
					var arrays := mi.mesh.surface_get_arrays(s)
					if arrays.is_empty():
						continue
					var material: Material = mi.get_surface_override_material(s)
					if material == null:
						material = mi.mesh.surface_get_material(s)
					var key := _material_key(material)
					var group: Dictionary = groups.get(key, {})
					if group.is_empty():
						group = _new_group(material)
						groups[key] = group
						order.append(key)
					_append(group, arrays, xf, bone, _vertex_colour(material), material)
	if order.is_empty():
		return {"ok": false}
	var out := ArrayMesh.new()
	for key in order:
		var group: Dictionary = groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = group["vertex"]
		arrays[Mesh.ARRAY_NORMAL] = group["normal"]
		arrays[Mesh.ARRAY_TEX_UV] = group["uv"]
		arrays[Mesh.ARRAY_BONES] = group["bones"]
		arrays[Mesh.ARRAY_WEIGHTS] = group["weights"]
		arrays[Mesh.ARRAY_INDEX] = group["index"]
		if bool(group["tinted"]):
			arrays[Mesh.ARRAY_COLOR] = group["colour"]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, group["material"])
	return {"ok": true, "mesh": out, "skin": skin}


## Concatenates one surface of one part into its material's group, rebasing the indices.
## `xf` moves a static part into the skeleton's bind space; `forced_bone` weights every vertex
## to one bone, which is how a weapon in a hand becomes part of the skinned mesh.
static func _append(group: Dictionary, arrays: Array, xf := Transform3D.IDENTITY, forced_bone := -1, colour := Color.WHITE, material: Material = null) -> void:
	var vertex: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertex.is_empty():
		return
	# One surface draws with one material, so when two materials that share a key land in the
	# same group one of them has to give. The largest contributor wins: a skeleton's blade is
	# 1125 of the 1205 vertices in the white group, and the eighty vertex trim piece that the
	# bake happened to meet first should not decide what the sword is drawn with.
	if material != null and not bool(group["tinted"]) and vertex.size() > int(group["winner"]):
		group["material"] = _drawn_material(material)
		group["winner"] = vertex.size()
	# a static part (a weapon) carries no bone data at all, and a missing attribute comes back
	# as null rather than as an empty array
	var normal: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var base: int = (group["vertex"] as PackedVector3Array).size()
	var g_vertex: PackedVector3Array = group["vertex"]
	var g_normal: PackedVector3Array = group["normal"]
	var g_uv: PackedVector2Array = group["uv"]
	var g_bones: PackedInt32Array = group["bones"]
	var g_weights: PackedFloat32Array = group["weights"]
	var g_index: PackedInt32Array = group["index"]
	for i in range(vertex.size()):
		vertex[i] = xf * vertex[i]
	g_vertex.append_array(vertex)
	if bool(group["tinted"]):
		var g_colour: PackedColorArray = group["colour"]
		for i in range(vertex.size()):
			g_colour.append(colour)
		group["colour"] = g_colour
	if normal.size() == vertex.size():
		g_normal.append_array(normal)
	else:
		for i in range(vertex.size()):
			g_normal.append(Vector3.UP)
	if uv.size() == vertex.size():
		g_uv.append_array(uv)
	else:
		for i in range(vertex.size()):
			g_uv.append(Vector2.ZERO)
	if forced_bone >= 0:
		for i in range(vertex.size()):
			g_bones.append(forced_bone)
			g_bones.append(0)
			g_bones.append(0)
			g_bones.append(0)
			g_weights.append(1.0)
			g_weights.append(0.0)
			g_weights.append(0.0)
			g_weights.append(0.0)
	elif bones.size() == vertex.size() * 4 and weights.size() == vertex.size() * 4:
		g_bones.append_array(bones)
		g_weights.append_array(weights)
	else:
		# a part without bone data cannot ride the skeleton: give it to bone 0, which keeps it
		# where the bind pose put it rather than dropping it out of the merge
		for i in range(vertex.size()):
			g_bones.append(0)
			g_bones.append(0)
			g_bones.append(0)
			g_bones.append(0)
			g_weights.append(1.0)
			g_weights.append(0.0)
			g_weights.append(0.0)
			g_weights.append(0.0)
	if index.is_empty():
		for i in range(vertex.size()):
			g_index.append(base + i)
	else:
		for i in range(index.size()):
			g_index.append(base + index[i])
	group["vertex"] = g_vertex
	group["normal"] = g_normal
	group["uv"] = g_uv
	group["bones"] = g_bones
	group["weights"] = g_weights
	group["index"] = g_index


## What two parts have to share to be drawn as one surface. Textured materials group by their
## texture; an untextured one groups by its colour, because a bat's purple body and its black
## eyes are two surfaces and not one black bat.
static func _material_key(material: Material) -> String:
	if material == null:
		return "none"
	if _collapse and _is_plain_flat(material):
		var plain := material as StandardMaterial3D
		return "plain:%s|%s|%d|%d|%d" % [plain.metallic, plain.roughness, plain.specular_mode, plain.cull_mode, plain.shading_mode]
	var std := material as StandardMaterial3D
	if std == null or std.albedo_texture == null:
		return "flat:%s" % (std.albedo_color.to_html() if std != null else "none")
	return MergeStatic._material_key(material)


## Whether every surface of this character is a plain flat colour. Only then are its materials
## folded into one vertex coloured surface: a character that also carries a textured or an
## emissive material (the skeletons) keeps the grouping it always had, so nothing about how it
## is lit changes.
static var _collapse := false


static func _only_plain_flat(root: Node3D, parts: Array) -> bool:
	var meshes: Array = []
	for part in parts:
		meshes.append(part)
	for row in _attachment_meshes(root):
		meshes.append(row["mesh"])
	var any := false
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var material: Material = mi.get_surface_override_material(s)
			if material == null:
				material = mi.mesh.surface_get_material(s)
			if not _is_plain_flat(material):
				return false
			any = true
	return any


## True for a material that is only a colour: no texture, no emission, no transparency, no
## per-material extras. Two of these that agree on every other setting differ by albedo alone,
## and albedo alone can ride in a vertex colour, which is how a bat's five flat materials
## become one surface and one draw call without a pixel changing.
static func _is_plain_flat(material: Material) -> bool:
	var std := material as StandardMaterial3D
	if std == null or std.get_class() != "StandardMaterial3D":
		return false
	return (std.albedo_texture == null and not std.emission_enabled and std.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and not std.vertex_color_use_as_albedo and std.next_pass == null and not std.normal_enabled
		and not std.rim_enabled and not std.clearcoat_enabled and not std.anisotropy_enabled
		and not std.heightmap_enabled and not std.subsurf_scatter_enabled and not std.backlight_enabled
		and not std.refraction_enabled and not std.detail_enabled and not std.ao_enabled
		and std.metallic_texture == null and std.roughness_texture == null
		and std.uv1_scale == Vector3.ONE and std.uv1_offset == Vector3.ZERO
		and std.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)


## The colour a vertex carries for a material: its albedo when the material is plain flat.
static func _vertex_colour(material: Material) -> Color:
	return (material as StandardMaterial3D).albedo_color if _collapse and _is_plain_flat(material) else Color.WHITE


## The material a group draws with, from the material one of its surfaces arrived with: a plain
## flat material becomes a copy with a white albedo that multiplies the vertex colour.
static func _drawn_material(material: Material) -> Material:
	if not (_collapse and _is_plain_flat(material)):
		return material
	var copy := (material as StandardMaterial3D).duplicate() as StandardMaterial3D
	copy.albedo_color = Color.WHITE
	copy.vertex_color_use_as_albedo = true
	copy.vertex_color_is_srgb = true
	return copy


## A merge group for one material key. A plain flat material starts a vertex coloured group:
## a copy of that material with a white albedo that multiplies the vertex colour, which is
## read as sRGB so the colour the material would have drawn is the colour that is drawn.
static func _new_group(material: Material) -> Dictionary:
	return {
		"material": _drawn_material(material),
		"tinted": _collapse and _is_plain_flat(material),
		"winner": 0,
		"colour": PackedColorArray(),
		"vertex": PackedVector3Array(),
		"normal": PackedVector3Array(),
		"uv": PackedVector2Array(),
		"bones": PackedInt32Array(),
		"weights": PackedFloat32Array(),
		"index": PackedInt32Array(),
	}


## True when two skins bind the same bones in the same order. Two parts of one glTF file
## often get their own `Skin` resource with identical binds, and those merge safely: what has
## to match is the rig, not the resource.
static func _same_rig(a: Skin, b: Skin) -> bool:
	if a == b:
		return true
	if a == null or b == null or a.get_bind_count() != b.get_bind_count():
		return false
	for i in range(a.get_bind_count()):
		if a.get_bind_bone(i) != b.get_bind_bone(i):
			return false
	return true


## A node's transform relative to an ancestor, walked up the parent chain.
static func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != ancestor:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf


## Every static mesh under a `BoneAttachment3D`, with the bone it rides. A weapon in a hand
## and the bat's eyes are both this: geometry pinned to one bone.
static func _attachment_meshes(root: Node3D) -> Array:
	var skeleton := _skeleton_of(root)
	var rows: Array = []
	if skeleton == null:
		return rows
	for node in root.find_children("*", "BoneAttachment3D", true, false):
		var holder := node as BoneAttachment3D
		var bone := skeleton.find_bone(holder.bone_name)
		if bone < 0:
			continue
		for child in holder.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi != null and mi.mesh != null:
				rows.append({"holder": holder, "bone": bone, "mesh": mi})
	return rows


## Every MeshInstance3D under `root` that is skinned to the model's own skeleton.
static func _skinned_parts(root: Node3D) -> Array:
	var parts: Array = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.skin != null and mi.mesh != null:
			parts.append(mi)
	return parts


## The first Skeleton3D under `root`.
static func _skeleton_of(root: Node3D) -> Skeleton3D:
	for node in root.find_children("*", "Skeleton3D", true, false):
		return node as Skeleton3D
	return null
