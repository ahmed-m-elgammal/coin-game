class_name Scenery
extends Node3D
## The forest, as one MultiMeshInstance3D per species per angular sector (T5.1).
##
## The prototype splits its jittered forest ring into 12 angular sectors with 3 species each
## because an instanced mesh is frustum culled as a whole: one ring sized mesh was never
## culled at all, so the camera paid for the whole forest every frame. The same split here
## means the sectors behind the camera are thrown away by the engine, and `visible_sectors`
## reports which ones survived for the debug draw.
##
## The props come from the simulation (`Sim.place_props`, random site 1), so the layout is the
## prototype's and the renderer does not place anything: it buckets what it is given. A prop's
## species is the `Balance.prop_kinds` row that lists its model, so the grouping is data.
##
## Nothing here reads the simulation after `build`.

const TAU := 6.283185307179586

## Per sector: the MultiMeshInstance3D nodes in it, and the box the sector occupies.
var _sectors: Array = []
var _sector_count := 0
var _species_count := 0
var _instance_count := 0
## The model -> species index map, from Balance.prop_kinds.
var _species_of: Dictionary = {}
## A sector with no props still gets a box for the debug draw, but no MultiMesh.
var _centres: PackedVector2Array = PackedVector2Array()


## Builds the forest. `props` is SimState.props; `bal` supplies the sector centre and the
## species rows; `perf` supplies the sector count (data, not a literal).
func build(props: Array, bal: Balance, perf: Perf) -> void:
	for child in get_children():
		child.queue_free()
	_sectors.clear()
	_centres.clear()
	_species_of.clear()
	_instance_count = 0
	_sector_count = maxi(1, perf.scenery_sectors if perf != null else 12)
	_species_count = maxi(1, bal.prop_kinds.size() if bal != null else 1)
	for i in range(bal.prop_kinds.size()):
		var row: PropKind = bal.prop_kinds[i]
		for model in row.models:
			_species_of[model] = i
	# bucket every prop by (sector, species), in the order the simulation placed them
	var buckets: Array = []
	for s in range(_sector_count):
		var per_species: Array = []
		for k in range(_species_count):
			per_species.append([])
		buckets.append(per_species)
	var cx: float = bal.base_x if bal != null else 0.0
	var cy: float = bal.base_y if bal != null else 0.0
	for prop in props:
		var dx: float = prop.x - cx
		var dy: float = prop.y - cy
		var angle := atan2(dy, dx)
		var sector: int = int(floor((angle + PI) / TAU * float(_sector_count))) % _sector_count
		var species: int = _species_of.get(prop.model, 0)
		buckets[sector][species].append(prop)
	# one MultiMeshInstance3D per non-empty (sector, species)
	var sector_boxes: Array = []
	for s in range(_sector_count):
		var box := AABB()
		var first := true
		var nodes: Array = []
		for k in range(_species_count):
			var rows: Array = buckets[s][k]
			if rows.is_empty():
				continue
			# the prototype rotates which model a sector uses, so the ring reads as a forest
			# without paying a MultiMesh for every species of every sector
			var row: PropKind = bal.prop_kinds[k]
			var count: int = maxi(1, row.models.size())
			var model: StringName = row.models[(s + k) % count]
			var mesh := StandIns.prop_mesh(k, model)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = rows.size()
			var mesh_box := mesh.get_aabb()
			# the sector box is the union of a sphere around each instance, fitted to the mesh:
			# conservative on purpose, because a box that is a little too big keeps a sector
			# one frame longer and a box that is too small pops a tree
			var reach: float = mesh_box.size.length() * 0.5
			var mid_y: float = mesh_box.get_center().y
			for i in range(rows.size()):
				var prop = rows[i]
				var basis := Basis.from_euler(Vector3(0.0, prop.rot, 0.0)).scaled_local(Vector3.ONE * prop.scale)
				var pos := Vector3(prop.x, 0.0, prop.y)
				mm.set_instance_transform(i, Transform3D(basis, pos))
				var r: float = reach * prop.scale
				var centre := pos + Vector3(0.0, mid_y * prop.scale, 0.0)
				var inst_box := AABB(centre - Vector3(r, r, r), Vector3(r, r, r) * 2.0)
				box = inst_box if first else box.merge(inst_box)
				first = false
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Sector%d_Species%d" % [s, k]
			mmi.multimesh = mm
			# a tree casts, a rock and a stump do too, but they are small; the ground and the
			# grass do not cast at all (docs/PERF.md 5.3)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
			nodes.append(mmi)
			_instance_count += rows.size()
		var angle_mid: float = (float(s) + 0.5) / float(_sector_count) * TAU - PI
		_centres.append(Vector2(cx + cos(angle_mid) * 15.0, cy + sin(angle_mid) * 15.0))
		_sectors.append({"nodes": nodes, "box": box, "count": _count_of(buckets[s])})
		sector_boxes.append(box)


## Which sectors the camera can see this frame, by the same frustum test the engine applies to
## a MultiMeshInstance3D's box. The debug draw colours these.
func visible_sectors(camera: Camera3D) -> Array:
	var out: Array = []
	if camera == null:
		for i in range(_sectors.size()):
			out.append(i)
		return out
	var planes := camera.get_frustum()
	for i in range(_sectors.size()):
		if _box_in_frustum(_sectors[i]["box"], planes):
			out.append(i)
	return out


func sector_count() -> int:
	return _sector_count


func species_count() -> int:
	return _species_count


func instance_count() -> int:
	return _instance_count


## How many MultiMeshInstance3D nodes the forest actually built: one per non-empty
## (sector, species), which is the draw call count of the forest.
func mesh_node_count() -> int:
	var n := 0
	for s in _sectors:
		n += (s["nodes"] as Array).size()
	return n


func sector_box(index: int) -> AABB:
	if index < 0 or index >= _sectors.size():
		return AABB()
	return _sectors[index]["box"]


func sector_centre(index: int) -> Vector2:
	if index < 0 or index >= _centres.size():
		return Vector2.ZERO
	return _centres[index]


func _count_of(per_species: Array) -> int:
	var n := 0
	for rows in per_species:
		n += (rows as Array).size()
	return n


## Godot's frustum planes face outward (`Camera3D.is_position_in_frustum` rejects a point
## that is over any one of them), so a box is entirely outside when all eight of its corners
## are over the same plane. Anything else touches the frustum and is kept: a sector that is
## kept when it could have been dropped costs one draw call, a sector dropped while visible
## is a hole in the forest.
static func _box_in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for plane in planes:
		var all_over := true
		for i in range(8):
			if not plane.is_point_over(box.get_endpoint(i)):
				all_over = false
				break
		if all_over:
			return false
	return true
