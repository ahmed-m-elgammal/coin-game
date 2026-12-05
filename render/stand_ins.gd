class_name StandIns
extends RefCounted
## The one place the game asks for a model. Every call site in `render/` goes through here.
##
## The art is not in the repository yet: `docs/ASSETS.md` lists 55 models and none of them
## exist (PLACEHOLDERS.md). E5 cannot wait for the art drop, so this factory answers with a
## primitive stand-in built to the data's own positions and scales, in the prototype's
## palette and proportions, so the framing, the read of the board and the draw call counts
## are the real ones. It is not art and it is not final.
##
## The swap, exactly:
##
## 1. Every function below asks the data first. `EnemyDef.scene_path`,
##    `TowerDef.level_scenes`, `TowerDef.baked_meshes` and `docs/ASSETS.md` already name the
##    real path for every model. If the file exists, it is loaded and the stand-in is not
##    built. So dropping the art at its manifest path is enough for enemies and towers: no
##    code change, no call site touched.
## 2. What has no path in the data yet (props, pads, castle, hut, kennel, helpers, coins,
##    tables, projectiles, ground) is a stand-in keyed by a species or a kind. The art drop
##    adds one `load()` per function here and deletes the primitive builder under it. That is
##    the whole diff, and it is this file.
##
## Colours are stand-in colours, not game numbers: they live here because art does, and they
## are replaced with the art, not tuned. Enemy tint comes from a hash of the kind id so no
## script branches on a content id (agents.md 1.2).

# --- the palette ---------------------------------------------------------------------
# The four ground colours are the ones already in scenes/main.tscn (the prototype's forest
# floor, meadow, dirt and clearing). The rest are flat-shaded kit colours: stone, wood,
# thatch, cloth, gold, bone and skin, picked so the board reads at a glance.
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

## Pad ring colours by plot kind (PadEntry.Kind's own names, not content ids).
const PAD_COLOURS := {
	&"build": Color(0.470, 0.640, 0.880),
	&"upgrade": Color(0.880, 0.740, 0.360),
	&"power": Color(0.880, 0.470, 0.360),
	&"repair": Color(0.560, 0.810, 0.520),
	&"forge": Color(0.720, 0.520, 0.880),
	&"kennel": Color(0.820, 0.610, 0.400),
	&"peon": Color(0.600, 0.760, 0.560),
}
## The colour a plot with no matching kind falls back to. A kind that is not in the table is
## a PadEntry enum the renderer has not learned yet, not a crash.
const PAD_DEFAULT := Color(0.700, 0.700, 0.700)

## One StandardMaterial3D per colour, so a pad ring of 26 plots does not build 26 materials.
static var _materials: Dictionary = {}
## Merged stand-in meshes, by key: species, tower level, enemy kind, prop model.
static var _meshes: Dictionary = {}


# =====================================================================================
# Enemies
# =====================================================================================

## One enemy view, from the data's own scene when it exists, else a stand-in.
## The pool owns the node after this returns it; nothing here reads the simulation.
static func enemy(def: EnemyDef) -> Node3D:
	var root := Node3D.new()
	root.name = "Enemy"
	if def != null and def.scene_path != "" and ResourceLoader.exists(def.scene_path):
		var packed := load(def.scene_path) as PackedScene
		if packed != null:
			var art := packed.instantiate() as Node3D
			if art != null:
				art.name = "Enemy"
				return art
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = enemy_mesh(def)
	body.material_override = MergeStatic.merged_material()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(body)
	return root


## The merged body mesh for a kind: one surface, so one enemy is two draw calls (colour and
## shadow), which is the merged-character number in docs/PERF.md 6.1.
##
## The shape reads the data, not the id: radius sets the width, `flying` flattens it and adds
## wings, `casts_heal` adds a staff, and the tint is a hash of the kind so two kinds are two
## colours without a branch on either.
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
	# body: a capsule of the data's radius, about three radii tall
	var body := CapsuleMesh.new()
	body.radius = r
	body.height = maxf(r * 3.0, 0.2)
	_part(root, body, tint, Vector3(0.0, r * 1.5, 0.0))
	# head: a little smaller, a shade lighter
	var head := SphereMesh.new()
	head.radius = r * 0.62
	head.height = r * 1.24
	head.radial_segments = 8
	head.rings = 4
	_part(root, head, tint.lightened(0.18), Vector3(0.0, r * 3.1, 0.0))
	# arms: two thin boxes, so a silhouette reads as a walker from the camera's angle
	var arm := BoxMesh.new()
	arm.size = Vector3(r * 0.35, r * 1.3, r * 0.35)
	_part(root, arm, tint.darkened(0.12), Vector3(r * 0.95, r * 1.7, 0.0), 0.0, Vector3.ONE)
	_part(root, arm, tint.darkened(0.12), Vector3(-r * 0.95, r * 1.7, 0.0), 0.0, Vector3.ONE)
	if def != null and def.flying:
		# wings: two flat boxes, wide and thin, so a flyer is legible from above
		var wing := BoxMesh.new()
		wing.size = Vector3(r * 1.8, r * 0.12, r * 1.1)
		_part(root, wing, tint.lightened(0.30), Vector3(r * 1.3, r * 2.6, 0.0))
		_part(root, wing, tint.lightened(0.30), Vector3(-r * 1.3, r * 2.6, 0.0))
	if def != null and def.casts_heal:
		# staff: a thin pole and a bright tip, the mage's read
		var pole := CylinderMesh.new()
		pole.top_radius = r * 0.08
		pole.bottom_radius = r * 0.08
		pole.height = r * 3.4
		pole.radial_segments = 6
		_part(root, pole, WOOD_DARK, Vector3(r * 1.35, r * 1.7, 0.0))
		var tip := SphereMesh.new()
		tip.radius = r * 0.28
		tip.height = r * 0.56
		tip.radial_segments = 6
		tip.rings = 3
		_part(root, tip, GOLD, Vector3(r * 1.35, r * 3.4, 0.0))
	var mesh := MergeStatic.bake_uncached(root)
	root.free()
	_meshes[key] = mesh
	return mesh


# =====================================================================================
# Towers
# =====================================================================================

## A tower at a level: the baked mesh as one MeshInstance3D, so one tower is one draw call
## plus its shadow pass. The level's mesh comes from the data's baked path, else from the
## data's level scene, else from the stand-in source scene, merged and cached.
static func tower(tower_id: StringName, def: TowerDef, level: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Tower"
	node.mesh = tower_mesh(tower_id, def, level)
	node.material_override = MergeStatic.merged_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


static func tower_mesh(tower_id: StringName, def: TowerDef, level: int) -> ArrayMesh:
	var lv: int = maxi(1, level)
	if def != null:
		# 1. the author-time bake, if the art pipeline has produced it
		if lv - 1 < def.baked_meshes.size():
			var baked_path: String = def.baked_meshes[lv - 1]
			if baked_path != "" and ResourceLoader.exists(baked_path):
				var loaded := load(baked_path) as ArrayMesh
				if loaded != null:
					return loaded
		# 2. the real level scene, if the art has landed
		if lv - 1 < def.level_scenes.size():
			var scene_path: String = def.level_scenes[lv - 1]
			if scene_path != "" and ResourceLoader.exists(scene_path):
				var packed := load(scene_path) as PackedScene
				if packed != null:
					var inst := packed.instantiate() as Node3D
					if inst != null:
						var key := "tower:%s:%d" % [tower_id, lv]
						var hit: ArrayMesh = _meshes.get(key)
						if hit != null:
							inst.free()
							return hit
						var mesh := MergeStatic.bake(inst, key)
						_meshes[key] = mesh
						inst.free()
						return mesh
	# 3. the stand-in, merged and cached per tower and level
	var key := "tower:%s:%d" % [tower_id, lv]
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
	var source := tower_source(tower_id, def, lv)
	var mesh := MergeStatic.bake(source, key)
	_meshes[key] = mesh
	source.free()
	return mesh


## The source scene the bake walks: an assembled tower with one MeshInstance3D per part, each
## with its own colour. This is what the art drop replaces with the real
## `scenes/units/towers/<id>_l<n>.tscn`; the bake tool does not care which it is given.
##
## The ladder reads at a glance, like ASSETS.md section 8 asks: the shaft grows, then a ring,
## then a mast, a banner, barrels, a taller shaft, and a crystal at level 7.
static func tower_source(tower_id: StringName, def: TowerDef, level: int) -> Node3D:
	var root := Node3D.new()
	root.name = "TowerSource"
	var lv: int = maxi(1, level)
	var max_levels: int = def.max_levels if def != null and def.max_levels > 0 else 7
	lv = mini(lv, max_levels)
	var grow: float = 1.0 + 0.06 * float(lv - 1)
	# base and plinth: stone, square, the footprint the pad reserved
	var base := BoxMesh.new()
	base.size = Vector3(1.0, 0.32, 1.0)
	_part(root, base, STONE_DARK, Vector3(0.0, 0.16, 0.0))
	var plinth := BoxMesh.new()
	plinth.size = Vector3(0.82, 0.22, 0.82)
	_part(root, plinth, STONE, Vector3(0.0, 0.43, 0.0))
	# shaft: wooden, taller every level
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.26
	shaft.bottom_radius = 0.30
	shaft.height = 0.9 * grow
	shaft.radial_segments = 8
	_part(root, shaft, WOOD, Vector3(0.0, 0.54 + 0.45 * grow, 0.0))
	# platform: the deck the crew stands on
	var deck_y: float = 0.54 + 0.9 * grow
	var deck := BoxMesh.new()
	deck.size = Vector3(0.96, 0.13, 0.96)
	_part(root, deck, WOOD_DARK, Vector3(0.0, deck_y, 0.0))
	# crenellations: four corner posts
	var post := BoxMesh.new()
	post.size = Vector3(0.15, 0.17, 0.15)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(root, post, STONE_LIGHT, Vector3(0.40 * sx, deck_y + 0.15, 0.40 * sz))
	if lv >= 2:
		# a stone band around the shaft
		var band := CylinderMesh.new()
		band.top_radius = 0.40
		band.bottom_radius = 0.40
		band.height = 0.14
		band.radial_segments = 8
		_part(root, band, STONE, Vector3(0.0, 0.54 + 0.45 * grow, 0.0))
	if lv >= 3:
		# a mast
		var mast := CylinderMesh.new()
		mast.top_radius = 0.05
		mast.bottom_radius = 0.06
		mast.height = 0.62
		mast.radial_segments = 6
		_part(root, mast, WOOD_DARK, Vector3(0.0, deck_y + 0.36, 0.0))
	if lv >= 4:
		# a banner on the mast
		var flag := BoxMesh.new()
		flag.size = Vector3(0.34, 0.22, 0.03)
		_part(root, flag, CLOTH, Vector3(0.19, deck_y + 0.55, 0.0))
	if lv >= 5:
		# two barrels on the deck
		var barrel := CylinderMesh.new()
		barrel.top_radius = 0.10
		barrel.bottom_radius = 0.10
		barrel.height = 0.26
		barrel.radial_segments = 6
		_part(root, barrel, IRON, Vector3(0.30, deck_y + 0.13, -0.30))
		_part(root, barrel, IRON, Vector3(-0.30, deck_y + 0.13, -0.30))
	if lv >= 6:
		# a second deck, higher: the level 6 silhouette
		var upper := BoxMesh.new()
		upper.size = Vector3(0.62, 0.11, 0.62)
		_part(root, upper, WOOD_DARK, Vector3(0.0, deck_y + 0.68, 0.0))
	if lv >= 7:
		# the crystal: level 7 adds one element, per ASSETS.md 8
		var crystal := SphereMesh.new()
		crystal.radius = 0.15
		crystal.height = 0.34
		crystal.radial_segments = 6
		crystal.rings = 3
		_part(root, crystal, GOLD, Vector3(0.0, deck_y + 0.95, 0.0))
	# the tower id tints the deck trim, so two towers read apart without a branch
	var trim := BoxMesh.new()
	trim.size = Vector3(1.0, 0.05, 1.0)
	_part(root, trim, _tint(tower_id, 0.35, 0.80), Vector3(0.0, 0.33, 0.0))
	return root


# =====================================================================================
# Props and scenery
# =====================================================================================

## One mesh per scenery species, merged so a species is one MultiMesh: a tree is a trunk and
## a canopy, and two MultiMeshes per species per sector would double the draw calls T5.1
## exists to keep down.
##
## Species order is the order of `Balance.prop_kinds`: 0 is the tree group, 1 the rocks, 2 the
## stumps and logs. A fourth group in the data falls back to a rock, which is a stand-in for a
## stand-in and is honest about it.
static func prop_mesh(species: int) -> ArrayMesh:
	var key := "prop:%d" % species
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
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
			var crown := CylinderMesh.new()
			crown.top_radius = 0.0
			crown.bottom_radius = 0.52
			crown.height = 1.0
			crown.radial_segments = 7
			crown.rings = 1
			_part(root, crown, LEAF_LIGHT, Vector3(0.0, 2.55, 0.0))
		1:
			var rock := SphereMesh.new()
			rock.radius = 0.42
			rock.height = 0.62
			rock.radial_segments = 6
			rock.rings = 3
			_part(root, rock, STONE, Vector3(0.0, 0.22, 0.0))
			var chip := SphereMesh.new()
			chip.radius = 0.20
			chip.height = 0.28
			chip.radial_segments = 5
			chip.rings = 2
			_part(root, chip, STONE_DARK, Vector3(0.34, 0.10, 0.12))
		_:
			var stump := CylinderMesh.new()
			stump.top_radius = 0.26
			stump.bottom_radius = 0.30
			stump.height = 0.36
			stump.radial_segments = 7
			_part(root, stump, BARK, Vector3(0.0, 0.18, 0.0))
			var top := CylinderMesh.new()
			top.top_radius = 0.24
			top.bottom_radius = 0.24
			top.height = 0.04
			top.radial_segments = 7
			_part(root, top, WOOD, Vector3(0.0, 0.37, 0.0))
			var log := CylinderMesh.new()
			log.top_radius = 0.15
			log.bottom_radius = 0.17
			log.height = 0.9
			log.radial_segments = 7
			# a log lies on its side: the cylinder's axis is Y, so it is rotated onto X
			_part(root, log, BARK, Vector3(0.42, 0.16, 0.18), 0.0, Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5))
	var mesh := MergeStatic.bake_uncached(root)
	root.free()
	_meshes[key] = mesh
	return mesh


# =====================================================================================
# Pads, tables, coins
# =====================================================================================

## A build plot: a ring in its kind's colour with a floor inside it, and a `Fill` child the
## world scales from nothing to full as the player pays. Two draw calls, and the second one
## only exists while a plot is being paid for.
static func pad(kind: StringName, radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Pad"
	var colour: Color = PAD_COLOURS.get(kind, PAD_DEFAULT)
	var ring := CylinderMesh.new()
	ring.top_radius = radius
	ring.bottom_radius = radius
	ring.height = 0.05
	ring.radial_segments = 24
	ring.rings = 1
	_part(root, ring, colour.darkened(0.25), Vector3(0.0, 0.02, 0.0))
	var floor_disc := CylinderMesh.new()
	floor_disc.top_radius = radius - 0.13
	floor_disc.bottom_radius = radius - 0.13
	floor_disc.height = 0.055
	floor_disc.radial_segments = 24
	floor_disc.rings = 1
	_part(root, floor_disc, colour.lightened(0.10), Vector3(0.0, 0.03, 0.0))
	# the fill: a disc that grows upward as the plot is paid for
	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	var fill_mesh := CylinderMesh.new()
	fill_mesh.top_radius = radius - 0.16
	fill_mesh.bottom_radius = radius - 0.16
	fill_mesh.height = 0.06
	fill_mesh.radial_segments = 24
	fill_mesh.rings = 1
	fill.mesh = fill_mesh
	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = colour.lightened(0.45)
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill_mat.albedo_color.a = 0.85
	fill.material_override = fill_mat
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.position = Vector3(0.0, 0.06, 0.0)
	fill.visible = false
	root.add_child(fill)
	return root


## The loot table beside a tower: a top and four legs, merged so it is one draw call.
static func table_mesh() -> ArrayMesh:
	var key := "table"
	var hit: ArrayMesh = _meshes.get(key)
	if hit != null:
		return hit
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
	var mesh := MergeStatic.bake_uncached(root)
	root.free()
	_meshes[key] = mesh
	return mesh


## One coin: a thin gold disc. Drawn 4,000 at a time by one MultiMesh (docs/ARCHITECTURE 11).
static func coin_mesh() -> Mesh:
	var hit: Mesh = _meshes.get("coin")
	if hit != null:
		return hit
	var coin := CylinderMesh.new()
	coin.top_radius = 0.10
	coin.bottom_radius = 0.10
	coin.height = 0.025
	coin.radial_segments = 10
	coin.rings = 1
	_meshes["coin"] = coin
	return coin


# =====================================================================================
# The castle, the hut and the kennel
# =====================================================================================

## The castle at a level, damaged or not. Three levels, per ASSETS.md section 10 (the port
## plan's five became three). A damaged castle is the same shape, darker, with rubble, so the
## state reads without a second model.
static func castle(level: int, damaged: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Castle"
	var lv: int = clampi(level, 1, 3)
	var stone: Color = STONE if not damaged else STONE.darkened(0.30)
	var keep := BoxMesh.new()
	keep.size = Vector3(2.6, 1.1, 2.6)
	_part(root, keep, stone, Vector3(0.0, 0.55, 0.0))
	var inner := BoxMesh.new()
	inner.size = Vector3(1.5, 0.9, 1.5)
	_part(root, inner, stone.lightened(0.08), Vector3(0.0, 1.55, 0.0))
	# four corner towers, taller with every level
	var turret := CylinderMesh.new()
	turret.top_radius = 0.26
	turret.bottom_radius = 0.30
	turret.height = 1.0 + 0.30 * float(lv)
	turret.radial_segments = 8
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(root, turret, stone.darkened(0.08), Vector3(1.20 * sx, 0.6 + turret.height * 0.5, 1.20 * sz))
	# the roof and the gate read the level: thatch, then slate, then a high roof and banners
	if lv >= 2:
		var roof := CylinderMesh.new()
		roof.top_radius = 0.0
		roof.bottom_radius = 1.15
		roof.height = 0.9
		roof.radial_segments = 4
		roof.rings = 1
		_part(root, roof, THATCH if lv == 2 else CLOTH.darkened(0.15), Vector3(0.0, 2.35, 0.0), PI * 0.25)
	var gate := BoxMesh.new()
	gate.size = Vector3(0.62, 0.78, 0.10)
	_part(root, gate, WOOD_DARK, Vector3(0.0, 0.39, 1.31))
	if lv >= 3:
		var banner := BoxMesh.new()
		banner.size = Vector3(0.22, 0.55, 0.04)
		_part(root, banner, CLOTH, Vector3(0.0, 2.95, 0.0))
		var high := BoxMesh.new()
		high.size = Vector3(1.0, 0.5, 1.0)
		_part(root, high, stone.lightened(0.05), Vector3(0.0, 2.20, 0.0))
	if damaged:
		var rubble := BoxMesh.new()
		rubble.size = Vector3(0.5, 0.22, 0.4)
		_part(root, rubble, STONE_DARK, Vector3(-1.25, 0.11, 0.55), 0.6)
		_part(root, rubble, STONE_DARK, Vector3(1.05, 0.09, -0.95), 1.2)
	return root


## The peasant hut, levels 1 to 5: a box that gains a chimney, a storey, a banner and a
## lantern, so the helper level is visible on the board.
static func hut(level: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Hut"
	var lv: int = clampi(level, 1, 5)
	var walls := BoxMesh.new()
	walls.size = Vector3(0.9, 0.6, 0.9)
	_part(root, walls, THATCH.darkened(0.25), Vector3(0.0, 0.30, 0.0))
	var roof := CylinderMesh.new()
	roof.top_radius = 0.0
	roof.bottom_radius = 0.78
	roof.height = 0.55
	roof.radial_segments = 4
	roof.rings = 1
	_part(root, roof, THATCH, Vector3(0.0, 0.86, 0.0), PI * 0.25)
	if lv >= 2:
		var chimney := BoxMesh.new()
		chimney.size = Vector3(0.14, 0.42, 0.14)
		_part(root, chimney, STONE_DARK, Vector3(0.26, 1.00, 0.22))
	if lv >= 3:
		var upper := BoxMesh.new()
		upper.size = Vector3(0.62, 0.42, 0.62)
		_part(root, upper, THATCH.darkened(0.18), Vector3(0.0, 1.24, 0.0))
	if lv >= 4:
		var banner := BoxMesh.new()
		banner.size = Vector3(0.12, 0.30, 0.03)
		_part(root, banner, CLOTH, Vector3(-0.40, 0.72, 0.42))
	if lv >= 5:
		var lantern := SphereMesh.new()
		lantern.radius = 0.09
		lantern.height = 0.18
		lantern.radial_segments = 6
		lantern.rings = 3
		_part(root, lantern, GOLD, Vector3(0.42, 0.62, 0.40))
	return root


## The kennel, levels 1 to 5: a low box with an arch, gaining a second bay and a flag.
static func kennel(level: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Kennel"
	var lv: int = clampi(level, 1, 5)
	var body := BoxMesh.new()
	body.size = Vector3(0.85, 0.45, 0.65)
	_part(root, body, WOOD, Vector3(0.0, 0.23, 0.0))
	var roof := CylinderMesh.new()
	roof.top_radius = 0.0
	roof.bottom_radius = 0.62
	roof.height = 0.34
	roof.radial_segments = 4
	roof.rings = 1
	_part(root, roof, WOOD_DARK, Vector3(0.0, 0.62, 0.0), PI * 0.25)
	var arch := BoxMesh.new()
	arch.size = Vector3(0.26, 0.30, 0.06)
	_part(root, arch, Color(0.12, 0.10, 0.09), Vector3(0.0, 0.16, 0.33))
	if lv >= 2:
		var bay := BoxMesh.new()
		bay.size = Vector3(0.45, 0.38, 0.55)
		_part(root, bay, WOOD.darkened(0.10), Vector3(0.64, 0.19, 0.0))
	if lv >= 3:
		var fence := BoxMesh.new()
		fence.size = Vector3(0.06, 0.24, 0.9)
		_part(root, fence, WOOD_DARK, Vector3(-0.55, 0.12, 0.0))
	if lv >= 4:
		var bowl := CylinderMesh.new()
		bowl.top_radius = 0.09
		bowl.bottom_radius = 0.06
		bowl.height = 0.07
		bowl.radial_segments = 6
		_part(root, bowl, STONE, Vector3(0.30, 0.035, 0.52))
	if lv >= 5:
		var flag := BoxMesh.new()
		flag.size = Vector3(0.16, 0.12, 0.02)
		_part(root, flag, CLOTH, Vector3(0.10, 0.92, 0.0))
	return root


# =====================================================================================
# Helpers and projectiles
# =====================================================================================

## A helper: the wolf and the peon. The kind is a HelperKind name from the pad data, not a
## content id.
static func helper(kind: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "Helper"
	if kind == &"dog":
		var body := BoxMesh.new()
		body.size = Vector3(0.42, 0.22, 0.20)
		_part(root, body, FUR, Vector3(0.0, 0.24, 0.0))
		var head := BoxMesh.new()
		head.size = Vector3(0.18, 0.16, 0.16)
		_part(root, head, FUR.lightened(0.10), Vector3(0.26, 0.30, 0.0))
		var tail := BoxMesh.new()
		tail.size = Vector3(0.20, 0.05, 0.05)
		_part(root, tail, FUR.darkened(0.15), Vector3(-0.28, 0.30, 0.0))
		var leg := BoxMesh.new()
		leg.size = Vector3(0.06, 0.20, 0.06)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_part(root, leg, FUR.darkened(0.20), Vector3(0.14 * sx, 0.10, 0.06 * sz))
	else:
		var body := CapsuleMesh.new()
		body.radius = 0.17
		body.height = 0.52
		_part(root, body, SKIN, Vector3(0.0, 0.30, 0.0))
		var hat := CylinderMesh.new()
		hat.top_radius = 0.20
		hat.bottom_radius = 0.20
		hat.height = 0.05
		hat.radial_segments = 8
		_part(root, hat, THATCH, Vector3(0.0, 0.60, 0.0))
		var basket := BoxMesh.new()
		basket.size = Vector3(0.20, 0.16, 0.16)
		_part(root, basket, WOOD, Vector3(-0.20, 0.34, 0.0))
	return root


## A projectile's mesh, by the shot's type name (`arrow`, `ball`, `bolt`; a type with no
## entry is drawn as an arrow). One mesh shared by every shot of that type.
static func shot_mesh(type: StringName) -> Mesh:
	var key := "shot:%s" % type
	var hit: Mesh = _meshes.get(key)
	if hit != null:
		return hit
	var mesh: Mesh
	if type == &"ball":
		var ball := SphereMesh.new()
		ball.radius = 0.10
		ball.height = 0.20
		ball.radial_segments = 6
		ball.rings = 3
		mesh = ball
	elif type == &"bolt":
		var bolt := BoxMesh.new()
		bolt.size = Vector3(0.55, 0.05, 0.05)
		mesh = bolt
	else:
		var arrow := BoxMesh.new()
		arrow.size = Vector3(0.45, 0.035, 0.035)
		mesh = arrow
	_meshes[key] = mesh
	return mesh


## The hero. The one real model the repository has (T1.2), so the player is drawn with the
## same UnitView the E1 spike used, clips and all.
static func hero() -> Node3D:
	var packed := load("res://scenes/units/character.tscn") as PackedScene
	if packed != null:
		var inst := packed.instantiate() as Node3D
		if inst != null:
			return inst
	# a scene that will not load must not take the run down with it: a capsule is enough to
	# see where the player is, and the error above says what happened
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

## The four ground discs, in the prototype's palette and radii from Balance: the forest
## floor, the meadow ring, the dirt ring and the clearing the pads sit on. One node with one
## material per disc, four draw calls, none of them casting shadows.
static func ground(world_size: float, play_radius: float, clearing_radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(world_size, world_size)
	_disc(root, plane, FOREST, 0.0, 0.0, 0.0)
	var meadow := CylinderMesh.new()
	meadow.top_radius = play_radius + 1.5
	meadow.bottom_radius = play_radius + 1.5
	meadow.height = 0.004
	meadow.radial_segments = 96
	meadow.rings = 1
	_disc(root, meadow, MEADOW, 0.0, 0.002, 0.0)
	var dirt := CylinderMesh.new()
	dirt.top_radius = clearing_radius + 0.25
	dirt.bottom_radius = clearing_radius + 0.25
	dirt.height = 0.004
	dirt.radial_segments = 64
	dirt.rings = 1
	_disc(root, dirt, DIRT, 0.0, 0.006, 0.0)
	var clearing := CylinderMesh.new()
	clearing.top_radius = clearing_radius
	clearing.bottom_radius = clearing_radius
	clearing.height = 0.004
	clearing.radial_segments = 64
	clearing.rings = 1
	_disc(root, clearing, CLEARING, 0.0, 0.010, 0.0)
	return root


# =====================================================================================
# Internals
# =====================================================================================

## One coloured part of a stand-in scene: the mesh, the colour the bake will read, and the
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


## The cached flat material for a stand-in colour.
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


## A stable stand-in tint for an id, so two kinds or two towers read apart without any script
## knowing which content it is looking at (agents.md 1.2).
static func _tint(id: StringName, saturation: float, value: float) -> Color:
	var h := float(abs(String(id).hash()) % 360) / 360.0
	return Color.from_hsv(h, saturation, value)


## Drop every cached mesh and material. Tests use it to prove a build really ran.
static func clear_cache() -> void:
	_meshes.clear()
	_materials.clear()
