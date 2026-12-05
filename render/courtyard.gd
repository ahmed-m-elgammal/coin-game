class_name Courtyard
extends Node3D
## The title's set dressing: the board stands in a walled courtyard, not a field. A fence ring
## with a gate and a path out of it, market stalls, banner poles that sway, corner towers,
## huts, a pond with rocks, lanterns, and a dense ring of trees, bushes, rocks and flowers
## beyond the wall. Everything is a piece of the CC0 Kenney Castle, Town and Nature kits (and
## the huts the game already builds), placed by a seeded layout so every run of the title
## looks the same. It draws only; the simulation never sees it.
##
## Numbers here are layout and scale in world units: radii, counts, heights and sway.

const CASTLE := "res://assets/models/kenney/castle/"
const TOWN := "res://assets/models/kenney/town/"
const HUTS := "res://assets/models/props/"

const FENCE_RADIUS := 7.4
const FENCE_STEP := 1.0
const GATE_ANGLE := 0.0
const GATE_HALF_WIDTH := 1.3
const PATH_LENGTH := 9.0
const SWAY := 0.07

var _banners: Array[Node3D] = []
var _t := 0.0
var _centre := Vector3.ZERO
## Every static piece, grouped by mesh: Mesh -> Array[Transform3D]. `_flush` turns each group
## into one MultiMesh, so hundreds of trees, fences and rocks cost a handful of draw calls
## instead of one node and one draw call each. Only the swaying banners stay as nodes.
var _batches: Dictionary = {}


func _process(delta: float) -> void:
	_t += delta
	for i in _banners.size():
		var b := _banners[i]
		b.rotation.z = sin(_t * 1.7 + i * 1.3) * SWAY
		b.rotation.x = cos(_t * 1.3 + i) * SWAY * 0.6


## Dress the board round `centre`.
func build(centre: Vector3, seed_value: int) -> void:
	for child in get_children():
		child.free()
	_banners.clear()
	_batches.clear()
	_centre = centre
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_ground_patches()
	_fence()
	_path()
	_stalls()
	_banner_poles()
	_towers()
	_huts()
	_pond(rng)
	_lanterns()
	_wild(rng)
	_flush()


func _piece(path: String, at: Vector3, yaw: float, scale_by: float = 1.0, batch: bool = true) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	if batch and _absorb(node, Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale_by), _centre + at)):
		node.free()
		return null
	node.position = _centre + at
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_by
	add_child(node)
	return node


## A nature-kit model as the game draws it (palette remapped), one mesh instance.
func _nature(model: StringName, at: Vector3, yaw: float, scale_by: float) -> void:
	var mesh := StandIns.prop_mesh(0, model)
	if mesh == null:
		return
	_batch(mesh, Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale_by), _centre + at))


func _batch(mesh: Mesh, xf: Transform3D) -> void:
	if not _batches.has(mesh):
		_batches[mesh] = []
	(_batches[mesh] as Array).append(xf)


## Move every mesh of a loaded piece into the batches, placed by `root_xf`. Returns false (and
## takes nothing) when the piece is not plain meshes: a material override, or any other kind of
## node that draws, has to stay a real node.
func _absorb(root: Node3D, root_xf: Transform3D) -> bool:
	var found: Array = []
	if not _collect(root, Transform3D.IDENTITY, found):
		return false
	for entry in found:
		_batch(entry[0] as Mesh, root_xf * (entry[1] as Transform3D))
	return not found.is_empty()


func _collect(node: Node, local: Transform3D, out: Array) -> bool:
	var here := local
	if node is Node3D:
		here = local * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override != null or mi.mesh == null:
			return false
		out.append([mi.mesh, here])
	elif node is GeometryInstance3D or node is AnimationPlayer or node is Skeleton3D:
		return false
	for child in node.get_children():
		if not _collect(child, here, out):
			return false
	return true


## One MultiMeshInstance3D per mesh.
func _flush() -> void:
	for mesh: Mesh in _batches:
		var xfs: Array = _batches[mesh]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = xfs.size()
		for i in xfs.size():
			multi.set_instance_transform(i, xfs[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		add_child(node)
	_batches.clear()


func _ring(radius: float, angle: float, y: float = 0.0) -> Vector3:
	return Vector3(cos(angle) * radius, y, sin(angle) * radius)


func _ground_patches() -> void:
	# a worn cobble ring just inside the fence, so the sand does not stop at a hard edge
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = FENCE_RADIUS - 0.2
	torus.outer_radius = FENCE_RADIUS + 0.9
	torus.rings = 48
	torus.ring_segments = 3
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.012, 1.0)
	ring.position = _centre + Vector3(0.0, 0.03, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.55, 0.42)
	mat.roughness = 1.0
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


func _fence() -> void:
	var count := int(TAU * FENCE_RADIUS / FENCE_STEP)
	for i in count:
		var a := TAU * i / count
		var d := absf(angle_difference(a, GATE_ANGLE)) * FENCE_RADIUS
		if d < GATE_HALF_WIDTH:
			continue
		# the fence piece runs along x, so it is turned to run round the ring
		_piece(TOWN + "fence.glb", _ring(FENCE_RADIUS, a), -a + PI * 0.5, 1.15)


func _path() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.70, 0.60, 0.42)
	mat.roughness = 1.0
	var strip := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(PATH_LENGTH, 0.03, GATE_HALF_WIDTH * 2.0)
	strip.mesh = box
	strip.material_override = mat
	strip.position = _centre + _ring(FENCE_RADIUS + PATH_LENGTH * 0.5 - 1.0, GATE_ANGLE, 0.03)
	strip.rotation.y = -GATE_ANGLE
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)


func _stalls() -> void:
	for a in [1.2, 2.6, 4.2, 5.3]:
		_piece(TOWN + "stall-red.glb", _ring(FENCE_RADIUS + 1.6, a), -a - PI * 0.5, 1.5)


func _banner_poles() -> void:
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var pole := _piece(CASTLE + "flag-banner-long.glb", _ring(FENCE_RADIUS - 0.5, a), -a, 1.0, false)
		if pole != null:
			_banners.append(pole)


func _towers() -> void:
	# four corner towers beyond the fence: base, mid and a roofed top stacked
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0 + 0.4
		var r := FENCE_RADIUS + 3.4
		_piece(CASTLE + "tower-square-base.glb", _ring(r, a), -a, 1.5)
		_piece(CASTLE + "tower-square-mid-windows.glb", _ring(r, a, 1.5), -a, 1.5)
		_piece(CASTLE + "tower-square-top-roof-high-windows.glb", _ring(r, a, 3.0), -a, 1.5)


func _huts() -> void:
	var levels := ["hut_l2.tscn", "hut_l3.tscn", "hut_l1.tscn", "hut_l4.tscn", "hut_l2.tscn"]
	for i in levels.size():
		var a := 0.7 + TAU * i / levels.size() + (0.2 if i % 2 == 0 else 0.0)
		_piece(HUTS + levels[i], _ring(FENCE_RADIUS + 5.2 + (i % 2) * 1.2, a), -a + PI, 1.5, false)


func _pond(rng: RandomNumberGenerator) -> void:
	var a := 3.9
	var c := _ring(FENCE_RADIUS + 6.8, a, 0.04)
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.4
	disc.bottom_radius = 2.4
	disc.height = 0.04
	disc.radial_segments = 32
	water.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.55, 0.85)
	mat.roughness = 0.2
	water.material_override = mat
	water.position = _centre + c
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	for i in 9:
		var ra := TAU * i / 9.0 + rng.randf() * 0.3
		_nature(&"stone_largeA" if i % 2 == 0 else &"rock_smallA", c + Vector3(cos(ra), 0.0, sin(ra)) * (2.5 + rng.randf() * 0.4), rng.randf() * TAU, 0.9 + rng.randf() * 0.6)


func _lanterns() -> void:
	for s in [-1.0, 1.0]:
		var at := _ring(FENCE_RADIUS, GATE_ANGLE) + Vector3(0.0, 0.0, s * (GATE_HALF_WIDTH + 0.4))
		_piece(TOWN + "lantern.glb", at, 0.0, 1.6)


func _wild(rng: RandomNumberGenerator) -> void:
	var trees := [&"tree_oak", &"tree_pineTallA", &"tree_fat", &"tree_pineRoundA", &"tree_default", &"tree_pineTallC"]
	var low := [&"plant_bush", &"plant_bushSmall", &"rock_smallA", &"rock_largeA", &"flower_redA", &"flower_yellowA", &"mushroom_red", &"stump_round", &"log"]
	for i in 150:
		var a := rng.randf() * TAU
		if absf(angle_difference(a, GATE_ANGLE)) < 0.22:
			continue
		var r := FENCE_RADIUS + 2.0 + rng.randf() * 10.0
		var at := _ring(r, a)
		if rng.randf() < 0.42:
			_nature(trees[rng.randi() % trees.size()], at, rng.randf() * TAU, 1.5 + rng.randf() * 0.9)
		else:
			_nature(low[rng.randi() % low.size()], at, rng.randf() * TAU, 1.3 + rng.randf() * 0.9)
