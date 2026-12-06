class_name StandIns
extends RefCounted
## The one place the game asks for a model. Every call site in `render/` goes through here.
##
## The art is in the repository now: the CC0 kits' pieces are assembled into the scenes in
## `scenes/units/` and `assets/models/` by `tools/author_art.gd`, and the data files name the
## scene each unit and tower uses (`EnemyDef.scene_path`, `TowerDef.level_scenes`,
## `BossDef.scene_path`). This factory loads those scenes, and it is also the place where a
## kit piece becomes the mesh the renderer wants: a tower is baked to one mesh per level, a
## scenery species is one mesh for a `MultiMesh`, a projectile is one mesh shared by every
## shot of its type.
##
## A primitive is still built when a scene or a model is missing, because a missing file has
## to be a visible stand-in rather than a crash. That fallback is not the art path: every
## path below tries the real model first, and `docs/ASSETS.md` section 3.2 carries the
## licence and the source for each pack the models come from.

# --- the palette ---------------------------------------------------------------------
# The four ground colours are the ones already in scenes/main.tscn (the prototype's forest
# floor, meadow, dirt and clearing). The rest are the stand-in colours, kept for the
# fallback primitives only: the real models carry their own materials.
const FOREST := Color(0.266667, 0.498039, 0.219608)
const MEADOW := Color(0.360784, 0.619608, 0.294118)
const DIRT := Color(0.560784, 0.478431, 0.309804)
const CLEARING := Color(0.768627, 0.682353, 0.486275)
const STONE := Color(0.647, 0.635, 0.596)
const STONE_DARK := Color(0.470, 0.462, 0.443)
const STONE_LIGHT := Color(0.760, 0.750, 0.710)
const WOOD := Color(0.545, 0.380, 0.235)
const WOOD_DARK := Color(0.380, 0.262, 0.165)
const THATCH := Color(0.820, 0.660, 0.330)
const CLOTH := Color(0.760, 0.250, 0.230)
const GOLD := Color(0.960, 0.790, 0.300)
const BONE := Color(0.880, 0.860, 0.780)
const IRON := Color(0.420, 0.430, 0.450)
const LEAF := Color(0.220, 0.430, 0.190)
const LEAF_LIGHT := Color(0.300, 0.530, 0.230)
const BARK := Color(0.330, 0.240, 0.160)
const FUR := Color(0.470, 0.360, 0.250)
const SKIN := Color(0.800, 0.640, 0.470)

## The build plot marker. A plot is one shape for every kind; what a plot does is in its
## label, not in a colour, so there is no per-kind palette here.
## Half the marker's width: the prototype's square is 1.4 tiles across.
const PAD_HALF := 0.7
## The rim: the plot's edge, inset from the corner. It replaces the prototype's dashed white
## frame, which read as tape stuck on the tan clearing; a rim reads as a socket cut into the
## ground, and one merged mesh is cheaper than twenty dash boxes.
const PAD_RIM := 0.14
const PAD_RIM_INSET := 0.015
const PAD_RIM_ALPHA := 0.95
## The gold `#ffd34d` of the rim and the fill, and the paler gold of the fill's leading edge:
## the front of the bar is what tells the player the plot is still being paid.
const PAD_GOLD := Color(1.0, 0.827451, 0.301961, 1.0)
const PAD_GOLD_LIP := Color(1.0, 0.949020, 0.686275, 1.0)
## How deep the leading edge is, as a fraction of the fill's length.
const PAD_LIP_DEPTH := 0.16
## How opaque the shadow socket is, and the gold that fills the plot as the player pays. The
## clearing is tan, so the shadow is the panels' navy rather than black.
const PAD_SOCKET_COLOUR := Color(0.043137, 0.062745, 0.113725)
const PAD_SOCKET_ALPHA := 0.38
const PAD_FILL_ALPHA := 0.55
## The marker's layers sit this far off the ground, so they paint over the clearing instead
## of fighting it for the same depth.
const PAD_SOCKET_Y := 0.02
const PAD_FILL_Y := 0.028
const PAD_RIM_Y := 0.036
## A plot that belongs to one tower (an upgrade plot) is drawn at this fraction of a plot.
const PAD_SMALL_SCALE := 0.72

# --- the kits ------------------------------------------------------------------------
const NATURE := "res://assets/models/kenney/nature/"
const TD := "res://assets/models/kenney/td/"
const PROPS := "res://assets/models/props/"
const SKELETON := "res://assets/models/kaykit/skeletons/"

## The Nature Kit ships in turquoise pastels; the prototype remaps those material names to the
## game's palette (port plan 2.5), and the remap is art, so it lives here. A material name
## that is not in the table keeps the colour the kit gave it.
const NATURE_COLOURS := {
	"grass": Color(0.353, 0.659, 0.263),
	"leafsGreen": Color(0.298, 0.620, 0.247),
	"leafsDark": Color(0.184, 0.478, 0.212),
	"stone": Color(0.639, 0.639, 0.678),
	"dirt": Color(0.561, 0.463, 0.322),
	"woodBark": Color(0.478, 0.322, 0.196),
	"woodBarkDark": Color(0.369, 0.243, 0.149),
	"woodInner": Color(0.851, 0.725, 0.549),
}

## What an armed enemy holds, by kind id: the weapon scene and the hand bone it sits in. The
## KayKit rigs have `handslot` bones for exactly this.
const ENEMY_WEAPONS := {
	&"warrior": [["Skeleton_Blade.gltf", "handslot.r"], ["Skeleton_Shield_Small_A.gltf", "handslot.l"]],
	&"boss": [["Skeleton_Blade.gltf", "handslot.r"], ["Skeleton_Shield_Small_A.gltf", "handslot.l"]],
	&"minion": [["Skeleton_Axe.gltf", "handslot.r"]],
	&"mage": [["Skeleton_Staff.gltf", "handslot.r"]],
}

## One StandardMaterial3D per colour, so a pad ring of 26 plots does not build 26 materials.
static var _materials: Dictionary = {}
## Merged meshes, by key: species, tower level, enemy kind, prop model.
static var _meshes: Dictionary = {}


# =====================================================================================
# Enemies
# =====================================================================================

## One enemy view, from the data's own scene. The scene is a UnitView: the model, its clips
## and its weapons. The pool owns the node after this returns it.
static func enemy(def: EnemyDef) -> Node3D:
	if def != null and def.scene_path != "" and ResourceLoader.exists(def.scene_path):
		var packed := load(def.scene_path) as PackedScene
		if packed != null:
			var art := packed.instantiate() as Node3D
			if art != null:
				art.name = "Enemy"
				# the character's nine or ten mesh parts are one mesh per material after this,
				# which is the draw call number docs/PERF.md 6.1 is about
				MergeSkinned.apply(art, "enemy:%s" % def.id, weapons_for(def.id))
				return art
	var root := Node3D.new()
	root.name = "Enemy"
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = enemy_mesh(def)
	body.material_override = MergeStatic.merged_material()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(body)
	return root


## What a hero holds, by weapon kind (`WeaponDef.Kind`): the weapon scene and the hand bone it
## sits in. The KayKit rigs have a `handslot` bone per hand for exactly this. Only the kinds with
## a model are listed: a flask or a falcon draws no hand prop here.
const HERO_WEAPONS := {
	WeaponDef.Kind.SWORD: ["res://assets/models/kaykit/adventurers/dagger.gltf", "handslot.r"],
	WeaponDef.Kind.BOW: ["res://assets/models/kaykit/adventurers/crossbow_1handed.gltf", "handslot.l"],
}


## Hang the hero's two weapons in its hands, from the hero's own data (`sword` and `alt`), so a
## hero's props follow its weapon kinds and this file never branches on a hero id. Returns how
## many it hung. A hero without a skeleton or a model for a kind just draws without that prop.
static func arm_hero(view: Node3D, hero: HeroDef) -> int:
	if view == null or hero == null:
		return 0
	var skeletons := view.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return 0
	var skeleton := skeletons[0] as Skeleton3D
	var hung := 0
	for weapon: WeaponDef in [hero.sword, hero.alt]:
		if weapon == null or not HERO_WEAPONS.has(weapon.kind):
			continue
		var row: Array = HERO_WEAPONS[weapon.kind]
		var bone := skeleton.find_bone(StringName(row[1]))
		var prop := _instance(str(row[0]))
		if bone < 0 or prop == null:
			continue
		var holder := BoneAttachment3D.new()
		holder.name = "Hand_" + str(row[1]).replace(".", "_")
		holder.bone_name = StringName(row[1])
		skeleton.add_child(holder)
		holder.add_child(prop)
		hung += 1
	return hung


## The weapons a kind carries, as [scene path, bone] pairs. A kind with none is unarmed.
static func weapons_for(kind: StringName) -> Array:
	var rows: Array = ENEMY_WEAPONS.get(kind, [])
	var out: Array = []
	for row in rows:
		out.append([SKELETON + str(row[0]), str(row[1])])
	return out


## The stand-in body for a kind, used only when the data's scene is missing. One surface, so
## one enemy is two draw calls, which is the merged-character number in docs/PERF.md 6.1.
static func enemy_mesh(def: EnemyDef) -> ArrayMesh:
	var kind: StringName = def.id if def != null else &""
	var key := "enemy:%s" % kind
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var r: float = def.radius if def != null and def.radius > 0.0 else 0.3
	var tint := _tint(kind, 0.42, 0.72)
	var root := Node3D.new()
	root.name = "EnemyStandIn"
	var body := CapsuleMesh.new()
	body.radius = r
	body.height = maxf(r * 3.0, 0.2)
	_part(root, body, tint, Vector3(0.0, r * 1.5, 0.0))
	var head := SphereMesh.new()
	head.radius = r * 0.62
	head.height = r * 1.24
	head.radial_segments = 8
	head.rings = 4
	_part(root, head, tint.lightened(0.18), Vector3(0.0, r * 3.1, 0.0))
	if def != null and def.flying:
		var wing := BoxMesh.new()
		wing.size = Vector3(r * 1.8, r * 0.12, r * 1.1)
		_part(root, wing, tint.lightened(0.30), Vector3(r * 1.3, r * 2.6, 0.0))
		_part(root, wing, tint.lightened(0.30), Vector3(-r * 1.3, r * 2.6, 0.0))
	var mesh := MergeStatic.bake_uncached(root)
	root.free()
	_meshes[key] = mesh
	return mesh


# =====================================================================================
# Towers
# =====================================================================================

## A tower at a level: the baked mesh as one MeshInstance3D, so one tower is one draw call
## plus its shadow pass.
static func tower(tower_id: StringName, def: TowerDef, level: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Tower"
	node.mesh = tower_mesh(tower_id, def, level)
	MergeStatic.dress(node)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


## The mesh for a level: the author-time bake when `tools/merge_static.gd` has written it,
## else the level scene merged and cached, else the primitive fallback.
static func tower_mesh(tower_id: StringName, def: TowerDef, level: int) -> ArrayMesh:
	var lv: int = maxi(1, level)
	if def != null:
		if lv - 1 < def.baked_meshes.size():
			var baked_path: String = def.baked_meshes[lv - 1]
			if baked_path != "" and ResourceLoader.exists(baked_path):
				var loaded := load(baked_path) as ArrayMesh
				if loaded != null:
					return loaded
		if lv - 1 < def.level_scenes.size():
			var scene_path: String = def.level_scenes[lv - 1]
			if scene_path != "" and ResourceLoader.exists(scene_path):
				var key := "tower:%s:%d" % [tower_id, lv]
				var hit: ArrayMesh = _meshes.get(key)
				if hit != null:
					return hit
				var packed := load(scene_path) as PackedScene
				if packed != null:
					var inst := packed.instantiate() as Node3D
					if inst != null:
						var mesh := MergeStatic.bake(inst, key)
						inst.free()
						_meshes[key] = mesh
						return mesh
	var key := "tower:%s:%d" % [tower_id, lv]
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var source := tower_source(tower_id, def, lv)
	var mesh := MergeStatic.bake(source, key)
	_meshes[key] = mesh
	source.free()
	return mesh


## The primitive tower, used only when a level scene is missing. The bake tool and the
## fallback path share it, so a missing file still shows a tower of the right height.
static func tower_source(tower_id: StringName, def: TowerDef, level: int) -> Node3D:
	var root := Node3D.new()
	root.name = "TowerSource"
	var lv: int = maxi(1, level)
	var max_levels: int = def.max_levels if def != null and def.max_levels > 0 else 7
	lv = mini(lv, max_levels)
	var grow: float = 1.0 + 0.06 * float(lv - 1)
	var base := BoxMesh.new()
	base.size = Vector3(1.0, 0.32, 1.0)
	_part(root, base, STONE_DARK, Vector3(0.0, 0.16, 0.0))
	var plinth := BoxMesh.new()
	plinth.size = Vector3(0.82, 0.22, 0.82)
	_part(root, plinth, STONE, Vector3(0.0, 0.43, 0.0))
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.26
	shaft.bottom_radius = 0.30
	shaft.height = 0.9 * grow
	shaft.radial_segments = 8
	_part(root, shaft, WOOD, Vector3(0.0, 0.54 + 0.45 * grow, 0.0))
	var deck_y: float = 0.54 + 0.9 * grow
	var deck := BoxMesh.new()
	deck.size = Vector3(0.96, 0.13, 0.96)
	_part(root, deck, WOOD_DARK, Vector3(0.0, deck_y, 0.0))
	var post := BoxMesh.new()
	post.size = Vector3(0.15, 0.17, 0.15)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(root, post, STONE_LIGHT, Vector3(0.40 * sx, deck_y + 0.15, 0.40 * sz))
	if lv >= 3:
		var mast := CylinderMesh.new()
		mast.top_radius = 0.05
		mast.bottom_radius = 0.06
		mast.height = 0.62
		mast.radial_segments = 6
		_part(root, mast, WOOD_DARK, Vector3(0.0, deck_y + 0.36, 0.0))
	if lv >= 4:
		var flag := BoxMesh.new()
		flag.size = Vector3(0.34, 0.22, 0.03)
		_part(root, flag, CLOTH, Vector3(0.19, deck_y + 0.55, 0.0))
	if lv >= 7:
		var crystal := SphereMesh.new()
		crystal.radius = 0.15
		crystal.height = 0.34
		crystal.radial_segments = 6
		crystal.rings = 3
		_part(root, crystal, GOLD, Vector3(0.0, deck_y + 0.95, 0.0))
	var trim := BoxMesh.new()
	trim.size = Vector3(1.0, 0.05, 1.0)
	_part(root, trim, _tint(tower_id, 0.35, 0.80), Vector3(0.0, 0.33, 0.0))
	return root


## What a tower level is baked from: the data's own level scene when the art is there, else
## the primitive stand-in. The bake tool, the tool's `--check` and `tests/test_merge_static.gd`
## all call this one function, so a bake on disk and a fresh bake in a test cannot disagree
## about what they baked.
static func tower_bake_source(tower_id: StringName, def: TowerDef, level: int) -> Node3D:
	var path := tower_source_name(def, level)
	if path.begins_with("res://"):
		var inst := _instance(path)
		if inst != null:
			return inst
	return tower_source(tower_id, def, level)


## Where `tower_bake_source` gets its geometry from, for a tool or a test to print: the level
## scene's path, or `primitive stand-in` when the data names no scene that exists.
static func tower_source_name(def: TowerDef, level: int) -> String:
	if def != null:
		var lv: int = maxi(1, level)
		if lv - 1 < def.level_scenes.size():
			var path: String = def.level_scenes[lv - 1]
			if path != "" and ResourceLoader.exists(path):
				return path
	return "primitive stand-in"


# =====================================================================================
# Props and scenery
# =====================================================================================

## One mesh per scenery model, merged so a model is one MultiMesh: the Nature Kit tree is a
## trunk and a canopy on two materials, and two MultiMeshes per model per sector would double
## the draw calls T5.1 exists to keep down. The kit's pastel materials are remapped to the
## game's palette here, per surface, so a trunk and its leaves keep their own colour.
static func prop_mesh(species: int, model: StringName = &"") -> ArrayMesh:
	var key := "prop:%s" % (model if model != &"" else str(species))
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var path := NATURE + String(model) + ".glb"
	if model != &"" and ResourceLoader.exists(path):
		var inst := _instance(path)
		if inst != null:
			_remap_nature(inst)
			var mesh := MergeStatic.bake_uncached(inst)
			inst.free()
			_meshes[key] = mesh
			return mesh
	var root := Node3D.new()
	root.name = "PropStandIn"
	match species:
		0:
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.10
			trunk.bottom_radius = 0.14
			trunk.height = 1.3
			trunk.radial_segments = 6
			_part(root, trunk, BARK, Vector3(0.0, 0.65, 0.0))
			var canopy := CylinderMesh.new()
			canopy.top_radius = 0.0
			canopy.bottom_radius = 0.78
			canopy.height = 1.7
			canopy.radial_segments = 7
			canopy.rings = 1
			_part(root, canopy, LEAF, Vector3(0.0, 1.95, 0.0))
		1:
			var rock := SphereMesh.new()
			rock.radius = 0.42
			rock.height = 0.62
			rock.radial_segments = 6
			rock.rings = 3
			_part(root, rock, STONE, Vector3(0.0, 0.22, 0.0))
		_:
			var stump := CylinderMesh.new()
			stump.top_radius = 0.26
			stump.bottom_radius = 0.30
			stump.height = 0.36
			stump.radial_segments = 7
			_part(root, stump, BARK, Vector3(0.0, 0.18, 0.0))
	var mesh := MergeStatic.bake_uncached(root)
	root.free()
	_meshes[key] = mesh
	return mesh


## Swaps the Nature Kit's pastel materials for the game's palette, per surface.
static func _remap_nature(inst: Node3D) -> void:
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var material := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if material == null:
				continue
			var colour: Color = NATURE_COLOURS.get(material.resource_name, material.albedo_color)
			mi.set_surface_override_material(s, _material(colour))


# =====================================================================================
# Pads, tables, coins
# =====================================================================================

## A build plot, drawn the way the prototype draws one (`makePad`): a white square at 18%
## on the ground, a white dashed frame around its edge, and a gold fill that grows from the
## near edge as the player pays. The kits have no pad model, and the prototype builds its
## plots from primitives too, so this is the game's own art rather than a stand-in for a
## missing one.
##
## The layers are unshaded and write no depth, which is what makes them read as paint on the
## ground at every zoom instead of as discs standing on it. The meshes and the materials are
## built once and shared by every plot: a plot is three draw calls, four while its fill is
## showing, and allocates nothing after the first.
##
## `Fill` is the child the world scales from nothing to full; `Frame` is the child the world
## recolours when the player can afford the plot.
static func pad(half: float = PAD_HALF) -> Node3D:
	var root := Node3D.new()
	root.name = "Pad"
	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = _pad_quad(half)
	base.material_override = _flat(Color(PAD_SOCKET_COLOUR, PAD_SOCKET_ALPHA))
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.position = Vector3(0.0, PAD_SOCKET_Y, 0.0)
	root.add_child(base)
	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	fill.mesh = _pad_fill_mesh(half)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the mesh starts at the near edge and runs to the far one, so scaling its z fills the
	# plot from that edge the way the prototype's does
	fill.position = Vector3(0.0, PAD_FILL_Y, half)
	fill.visible = false
	root.add_child(fill)
	var frame := MeshInstance3D.new()
	frame.name = "Frame"
	frame.mesh = pad_rim_mesh(half)
	frame.material_override = pad_frame_material(false)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.position = Vector3(0.0, PAD_RIM_Y, 0.0)
	root.add_child(frame)
	return root


## The gold a plot fills with: one bar that starts at the near edge and runs to the far one,
## and a paler strip at the far end, which is the leading edge of the payment. Both surfaces
## carry their own material, so the strip stays the front of the bar however far it has grown.
static func _pad_fill_mesh(half: float) -> ArrayMesh:
	var key := "pad_fill:%.3f" % half
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var mesh := ArrayMesh.new()
	var near: float = 0.0
	var far: float = -half * 2.0
	var lip: float = far * (1.0 - PAD_LIP_DEPTH)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _pad_quad_arrays(half, near, far))
	mesh.surface_set_material(0, _flat(Color(PAD_GOLD.r, PAD_GOLD.g, PAD_GOLD.b, PAD_FILL_ALPHA)))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _pad_quad_arrays(half, lip, far))
	mesh.surface_set_material(1, _flat(Color(PAD_GOLD_LIP, 0.92)))
	_meshes[key] = mesh
	return mesh


## The square a plot stands on, centred on the plot.
static func _pad_quad(half: float) -> ArrayMesh:
	var key := "pad_quad:%.3f" % half
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _pad_quad_arrays(half, -half, half))
	_meshes[key] = mesh
	return mesh


## One flat quad between two depths, with the normal up: the shared shape behind the socket
## and the fill.
static func _pad_quad_arrays(half: float, near: float, far: float) -> Array:
	var verts := PackedVector3Array([
		Vector3(-half, 0.0, near), Vector3(half, 0.0, near),
		Vector3(half, 0.0, far), Vector3(-half, 0.0, far),
	])
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var uvs := PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	return arrays


## The rim around a plot: four thin quads, one a side, merged into one mesh, so a ring of
## plots is one draw call each. It sits inset from the corner and inside the socket, which is
## what makes the plot read as a hole in the ground rather than a sticker on it.
static func pad_rim_mesh(half: float) -> ArrayMesh:
	var key := "pad_rim:%.3f" % half
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var root := Node3D.new()
	root.name = "PadRim"
	# measured against the prototype's own 0.7 half, so a bigger plot keeps the proportions
	var k: float = half / PAD_HALF
	var thick: float = PAD_RIM * k
	var outer: float = half - PAD_RIM_INSET * k
	var inner: float = outer - thick
	var mid: float = (outer + inner) * 0.5
	for side in range(4):
		var box := BoxMesh.new()
		box.size = Vector3(outer * 2.0, 0.002, thick) if side < 2 else Vector3(thick, 0.002, inner * 2.0)
		var pos := Vector3(0.0, 0.0, mid if side == 0 else -mid)
		if side >= 2:
			pos = Vector3(mid if side == 2 else -mid, 0.0, 0.0)
		_part(root, box, PAD_GOLD, pos)
	var mesh := MergeStatic.bake_uncached(root)
	root.free()
	_meshes[key] = mesh
	return mesh


## The hexed look: one flat violet laid over a tower as its material override while a hex has
## it switched off, restored to the tower's own materials when the hex wears off. Shared, so
## every hexed tower is one material, and an override costs no draw call: the mesh is drawn
## once either way, which is why this is a tint and not a second shell.
const HEX_VIOLET := Color(0.608, 0.365, 0.898)
const HEX_ALPHA := 0.55


static func tower_hex_material() -> StandardMaterial3D:
	var key := "tower_hex"
	var hit: StandardMaterial3D = _materials.get(key)
	if hit != null:
		return hit
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(HEX_VIOLET.r, HEX_VIOLET.g, HEX_VIOLET.b, HEX_ALPHA)
	# lit, not flat: a solid violet silhouette reads as a missing model, while a lit violet
	# tower keeps its rings and its form and reads as the tower it is, hexed
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_receive_shadows = true
	_materials[key] = mat
	return mat


## The rim's material: gold at rest, full gold while the player can pay the plot. Shared, so
## the affordable plots pulse together, which is what the prototype's own single sine does.
static func pad_frame_material(affordable: bool) -> StandardMaterial3D:
	var key := "pad_frame:%s" % str(affordable)
	var hit: StandardMaterial3D = _materials.get(key)
	if hit != null:
		return hit
	var mat := _flat(Color(PAD_GOLD_LIP, 1.0) if affordable else Color(PAD_GOLD, PAD_RIM_ALPHA))
	_materials[key] = mat
	return mat


## The affordable frame's brightness, `0.75` to `1.0` of the gold. The prototype pulses
## `0.75 + pulse * 0.35` and lets the display clamp the top of it, so the visible pulse is the
## climb from three quarters, which is what this reproduces.
static func set_pad_frame_pulse(brightness: float) -> void:
	var mat := pad_frame_material(true)
	mat.albedo_color = Color(PAD_GOLD.r * brightness, PAD_GOLD.g * brightness, PAD_GOLD.b * brightness, 1.0)


## A flat colour that ignores the light: a mark on the ground, not a surface standing on it.
static func _flat(colour: Color) -> StandardMaterial3D:
	var key := "flat:%s" % colour.to_html(true)
	var hit: StandardMaterial3D = _materials.get(key)
	if hit != null:
		return hit
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if colour.a < 1.0:
		# a translucent mark does not write depth: two plots that overlap, and a plot over
		# its own fill, blend instead of cutting each other
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_materials[key] = mat
	return mat


## The loot table beside a tower: the Fantasy Town stall, baked to one mesh.
static func table_mesh() -> ArrayMesh:
	var key := "table"
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var mesh: ArrayMesh = null
	var inst := _instance(PROPS + "table.tscn")
	if inst != null:
		mesh = MergeStatic.bake_uncached(inst)
		inst.free()
	if mesh == null or mesh.get_surface_count() == 0:
		var root := Node3D.new()
		root.name = "TableStandIn"
		var top := BoxMesh.new()
		top.size = Vector3(0.72, 0.07, 0.50)
		_part(root, top, WOOD, Vector3(0.0, 0.46, 0.0))
		var leg := BoxMesh.new()
		leg.size = Vector3(0.07, 0.46, 0.07)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_part(root, leg, WOOD_DARK, Vector3(0.29 * sx, 0.23, 0.19 * sz))
		mesh = MergeStatic.bake_uncached(root)
		root.free()
	_meshes[key] = mesh
	return mesh


## One coin: a thin gold disc. The kits have no coin, the prototype builds its own, and the
## whole field is one MultiMesh, so the coin stays a primitive on purpose.
static func coin_mesh() -> Mesh:
	var hit: Mesh = _meshes.get("coin")
	if hit != null:
		return hit
	var coin := CylinderMesh.new()
	coin.top_radius = 0.10
	coin.bottom_radius = 0.10
	coin.height = 0.03
	coin.radial_segments = 14
	coin.rings = 1
	_meshes["coin"] = coin
	return coin


## One authored scene, merged to a mesh per material and returned as a single node. The castle,
## the hut and the kennel are static scenes of 9 to 49 kit pieces (docs/ASSETS.md), each one a
## draw call for the colour pass and another for the shadow pass, and nothing in them moves
## or is addressed by name. The merge is the one the towers already use (MergeStatic), cached
## per scene path, so a level swap does not merge twice.
static func _merged_scene(path: String, node_name: String) -> Node3D:
	var inst := _instance(path)
	if inst == null:
		return null
	var key := "scene:%s" % path
	var mesh: ArrayMesh = MergeStatic.bake(inst, key)
	inst.free()
	if mesh == null or mesh.get_surface_count() == 0:
		return _instance(path)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	MergeStatic.dress(mi)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


# =====================================================================================
# The castle, the hut and the kennel
# =====================================================================================

## The castle at a level, damaged or not, assembled from the Castle Kit by
## `tools/author_art.gd`. A damaged castle is its own scene: the walls are broken open and
## the rubble is on the ground.
static func castle(level: int, damaged: bool) -> Node3D:
	var lv: int = clampi(level, 1, 3)
	var path := "%scastle_l%d%s.tscn" % [PROPS, lv, "_dmg" if damaged else ""]
	var inst := _merged_scene(path, "Castle")
	if inst != null:
		return inst
	var root := Node3D.new()
	root.name = "Castle"
	var keep := BoxMesh.new()
	keep.size = Vector3(2.6, 1.1, 2.6)
	_part(root, keep, STONE if not damaged else STONE.darkened(0.30), Vector3(0.0, 0.55, 0.0))
	var turret := CylinderMesh.new()
	turret.top_radius = 0.26
	turret.bottom_radius = 0.30
	turret.height = 1.0 + 0.30 * float(lv)
	turret.radial_segments = 8
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(root, turret, STONE.darkened(0.08), Vector3(1.20 * sx, 0.6 + turret.height * 0.5, 1.20 * sz))
	return root


## The peasant hut, levels 1 to 5: the Fantasy Town Kit walls and roof, one scene per level.
static func hut(level: int) -> Node3D:
	var lv: int = clampi(level, 1, 5)
	var inst := _merged_scene("%shut_l%d.tscn" % [PROPS, lv], "Hut")
	if inst != null:
		return inst
	var root := Node3D.new()
	root.name = "Hut"
	var walls := BoxMesh.new()
	walls.size = Vector3(0.9, 0.6, 0.9)
	_part(root, walls, THATCH.darkened(0.25), Vector3(0.0, 0.30, 0.0))
	return root


## The kennel, levels 1 to 5: a low wooden bay that gains a fence, a second bay, a banner and
## a lantern with the level.
static func kennel(level: int) -> Node3D:
	var lv: int = clampi(level, 1, 5)
	var inst := _merged_scene("%skennel_l%d.tscn" % [PROPS, lv], "Kennel")
	if inst != null:
		return inst
	var root := Node3D.new()
	root.name = "Kennel"
	var body := BoxMesh.new()
	body.size = Vector3(0.85, 0.45, 0.65)
	_part(root, body, WOOD, Vector3(0.0, 0.23, 0.0))
	return root


# =====================================================================================
# Helpers and projectiles
# =====================================================================================

## A helper: the wolf that walks with the player and the peon that carries the coins. Both
## are the kits' own characters with their own clips.
static func helper(kind: StringName) -> Node3D:
	var path := PROPS + ("helper_wolf.tscn" if kind == &"dog" else "helper_peon.tscn")
	var inst := _instance(path)
	if inst != null:
		return inst
	var root := Node3D.new()
	root.name = "Helper"
	if kind == &"dog":
		var body := BoxMesh.new()
		body.size = Vector3(0.42, 0.22, 0.20)
		_part(root, body, FUR, Vector3(0.0, 0.24, 0.0))
	else:
		var body := CapsuleMesh.new()
		body.radius = 0.17
		body.height = 0.52
		_part(root, body, SKIN, Vector3(0.0, 0.30, 0.0))
	return root


## A projectile's mesh, by the shot's type name (`arrow`, `ball`, `bolt`). One mesh shared by
## every shot of that type, from the Tower Defense Kit's own ammo.
static func shot_mesh(type: StringName) -> Mesh:
	var key := "shot:%s" % type
	var hit: Mesh = _meshes.get(key)
	if hit != null:
		return hit
	var file := "weapon-ammo-arrow.glb"
	var scale := 0.6
	if type == &"ball":
		file = "weapon-ammo-cannonball.glb"
		scale = 0.9
	var mesh: Mesh = null
	var inst := _instance(TD + file)
	if inst != null:
		inst.scale = Vector3.ONE * scale
		mesh = MergeStatic.bake_uncached(inst)
		inst.free()
	if mesh == null or mesh.get_surface_count() == 0:
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.035, 0.035)
		mesh = box
	_meshes[key] = mesh
	return mesh


## The hero. The player is the KayKit rogue with a dagger and a crossbow, drawn with the same
## UnitView the E1 spike used. A run whose hero names its own scene gets that scene (T9.2), so
## a hero's silhouette is its data and this file never branches on a hero id.
static func hero(scene_path: String = "") -> Node3D:
	var packed: PackedScene = null
	if scene_path != "":
		packed = load(scene_path) as PackedScene
	if packed == null:
		packed = load("res://scenes/units/character.tscn") as PackedScene
	if packed != null:
		var inst := packed.instantiate() as Node3D
		if inst != null:
			return inst
	var root := Node3D.new()
	root.name = "Hero"
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 0.9
	_part(root, body, CLOTH, Vector3(0.0, 0.45, 0.0))
	return root


# =====================================================================================
# Ground
# =====================================================================================

## How far the ground's edges wander, and how wide the rim behind the clearing's fill is. The
## prototype draws both from `blobPts` (view.ts): the clearing at radius cr with 0.35 jitter over
## 28 points, the forest's inner edge at 0.6 over 40.
const CLEARING_JITTER := 0.35
const MEADOW_JITTER := 0.6
const CLEARING_RIM := 0.25

## The ground, in the prototype's palette and radii from Balance. The kits have no ground model,
## and the prototype draws its board the same way: a base plane, then the forest's inner edge,
## the clearing's rim and the clearing itself, each an irregular blob rather than a circle.
##
## The wobble is not decoration. A circle on a plane reads as a disc lying on a lawn; the
## prototype's board reads as a clearing because its edge wanders and the rim behind it wanders
## with it. `seed_value` is the run's seed, so a seed gives the same outline every time.
static func ground(world_size: float, play_radius: float, clearing_radius: float,
		seed_value: int = 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(world_size, world_size)
	_disc(root, plane, FOREST, 0.0, 0.0, 0.0)
	var phase: float = float(absi(seed_value) % 628) * 0.01
	_blob(root, play_radius + 1.5, MEADOW_JITTER, 40, phase + 3.1, MEADOW, 0.002)
	_blob(root, clearing_radius + CLEARING_RIM, CLEARING_JITTER, 28, phase, DIRT, 0.006)
	_blob(root, clearing_radius, CLEARING_JITTER, 28, phase, CLEARING, 0.010)
	return root


## One irregular flat disc: a fan from the centre out to `points` points round the edge, each
## pushed in or out by two sine waves of different frequency, which is the prototype's outline.
## The normal is written by hand and the material is drawn from both sides, so the ground cannot
## go unlit or show a hole on a winding mistake.
static func _blob(parent: Node3D, radius: float, jitter: float, points: int, phase: float,
		colour: Color, y: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(points):
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP)
		st.add_vertex(_blob_point(radius, jitter, float(k) / float(points) * TAU, phase))
		st.set_normal(Vector3.UP)
		st.add_vertex(_blob_point(radius, jitter, float(k + 1) / float(points) * TAU, phase))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _ground_material(colour)
	mi.position = Vector3(0.0, y, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## A point on a blob's edge at angle `a`: the prototype's `blobPts` radius, two waves deep.
static func _blob_point(radius: float, jitter: float, a: float, phase: float) -> Vector3:
	var r: float = radius + sin(a * 3.0 + phase) * jitter + sin(a * 7.0 + phase * 2.0) * jitter * 0.5
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


## A flat ground material drawn from both sides, so a fan triangle cannot vanish on a winding
## mistake and the ground never shows a hole when the camera is low.
static func _ground_material(colour: Color) -> StandardMaterial3D:
	var key := "ground:" + colour.to_html(false)
	var hit: StandardMaterial3D = _materials.get(key)
	if hit != null:
		return hit
	var mat := _material(colour).duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = mat
	return mat


# =====================================================================================
# Internals
# =====================================================================================

## A scene from `res://`, or null when it is not there. A missing file is the fallback path,
## not an error: the caller builds its primitive and the board still draws.
static func _instance(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as Node3D


## One coloured part of a fallback scene: the mesh, the colour the bake will read, and the
## transform in the parent's space.
static func _part(parent: Node3D, mesh: Mesh, colour: Color, pos: Vector3, rot_y := 0.0, scale := Vector3.ONE, rot_xyz := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(colour)
	var basis := Basis.from_euler(rot_xyz) * Basis.from_euler(Vector3(0.0, rot_y, 0.0))
	mi.transform = Transform3D(basis.scaled_local(scale), pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func _disc(parent: Node3D, mesh: Mesh, colour: Color, x: float, y: float, z: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(colour)
	mi.position = Vector3(x, y, z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## The cached flat material for a colour.
static func _material(colour: Color) -> StandardMaterial3D:
	var key := colour.to_html(false)
	var hit: StandardMaterial3D = _materials.get(key)
	if hit != null:
		return hit
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.metallic = 0.0
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_materials[key] = mat
	return mat


## A stable tint for an id, so two kinds or two towers read apart without any script knowing
## which content it is looking at (agents.md 1.2).
static func _tint(id: StringName, saturation: float, value: float) -> Color:
	var h := float(abs(String(id).hash()) % 360) / 360.0
	return Color.from_hsv(h, saturation, value)


## Drop every cached mesh and material. Tests use it to prove a build really ran.
static func clear_cache() -> void:
	_meshes.clear()
	_materials.clear()
