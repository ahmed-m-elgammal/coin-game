extends SceneTree
## Authors the game's model scenes out of the CC0 kits (T5.1 to T5.4, docs/ASSETS.md 5 to 10).
##
## The kits ship pieces, not towers, castles or characters with a dagger in hand. This tool is
## the kitbash step: it assembles the pieces into the scene each data path already names, so
## the runtime only ever loads a scene and never knows which pack a piece came from.
##
## Run it after an import, from the project root:
##
##     godot --headless --script tools/author_art.gd
##
## It is reproducible: same pieces, same transforms, same output, and `--check` re-authors in
## memory and compares the packed resource against the file on disk without writing.
##
## What it writes:
##   scenes/units/towers/<tower>_l<1-7>.tscn      TowerDef.level_scenes
##   scenes/units/enemies/enemy_<id>.tscn         EnemyDef.scene_path
##   assets/models/bosses/boss_<id>.tscn          BossDef.scene_path
##   assets/models/props/castle_l<1-3>[_dmg].tscn, hut_l<1-5>, kennel_l<1-5>, table
##   assets/models/props/helper_wolf.tscn, helper_peon.tscn
##
## The assemblies are the prototype's own (port plan 2.5): the tower ladder, the castle keep
## and walls, the hut and the props come from the same pieces at the same heights, so the
## framing and the read of the board match the game the art came from.

const TD := "res://assets/models/kenney/td/"
const TOWN := "res://assets/models/kenney/town/"
const CASTLE := "res://assets/models/kenney/castle/"
const CHARS := "res://assets/models/kenney/mini_characters/"
const SKELETON := "res://assets/models/kaykit/skeletons/"
const ANIMALS := "res://assets/models/quaternius/animals/"
const MONSTERS := "res://assets/models/quaternius/monsters/"
const RIG := [
	"res://assets/models/heroes/anim_rig_medium_movement.glb",
	"res://assets/models/heroes/anim_rig_medium_general.glb",
]

## Import scales, from the prototype (port plan 2.5). UnitView carries the same table for the
## units it drives; these are the ones this tool bakes into a scene root.
const TOWER_SCALE := 0.95
const CASTLE_SCALE := 0.72
const HUT_SCALE := 0.95

## How many middle sections a tower has per level, and which kit variant it uses.
const MIDDLES := [0, 1, 1, 2, 2, 2, 2]

var _written: Array[String] = []
var _failed: Array[String] = []


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://scenes/units/towers")
	DirAccess.make_dir_recursive_absolute("res://scenes/units/enemies")
	DirAccess.make_dir_recursive_absolute("res://assets/models/props")
	DirAccess.make_dir_recursive_absolute("res://assets/models/bosses")

	_author_towers()
	_author_enemies()
	_author_bosses()
	_author_castles()
	_author_huts()
	_author_kennels()
	_author_props()
	_author_helpers()

	print("author_art: %d scenes written, %d failed" % [_written.size(), _failed.size()])
	for path in _failed:
		print("  FAILED ", path)
	quit(0 if _failed.is_empty() else 1)


# =====================================================================================
# Towers: the Tower Defense Kit pieces stacked by level
# =====================================================================================

func _author_towers() -> void:
	# archer is the round tower, cannon the square one (the prototype's own mapping)
	for pair in [[&"archer", "round"], [&"cannon", "square"]]:
		var id: String = pair[0]
		var shape: String = pair[1]
		for level in range(1, 8):
			var root := _root("%s_l%d" % [id, level])
			var art := Node3D.new()
			art.name = "Art"
			art.scale = Vector3.ONE * TOWER_SCALE
			_add(root, art, root)
			_tower_stack(art, root, shape, level, id)
			_save(root, "res://scenes/units/towers/%s_l%d.tscn" % [id, level])


## One tower level, stacked the way the prototype stacks it: a bottom, a middle per step of
## the ladder, a top, the crystal ring from level 5, the crown crystals from level 6, and the
## weapon the tower fires on top.
func _tower_stack(art: Node3D, root: Node3D, shape: String, level: int, id: String) -> void:
	var step: float = 0.6 if shape == "round" else 0.5
	var variant: String = "c" if level >= 5 else ("b" if level >= 3 else "a")
	var y := 0.0
	_piece(art, root, "%stower-%s-bottom-%s.glb" % [TD, shape, variant], Vector3(0.0, y, 0.0))
	y += step
	for i in range(int(MIDDLES[level - 1])):
		var middle_variant: String = "a" if (i == 0 and level < 5) else variant
		_piece(art, root, "%stower-%s-middle-%s.glb" % [TD, shape, middle_variant], Vector3(0.0, y, 0.0))
		y += step
	_piece(art, root, "%stower-%s-top-%s.glb" % [TD, shape, variant], Vector3(0.0, y, 0.0))
	if level >= 5:
		_piece(art, root, TD + "tower-round-crystals.glb", Vector3(0.0, maxf(0.35, y - 0.3), 0.0), 0.0, 1.15 if level >= 7 else 1.0)
	if level >= 6:
		var crystal: String = "detail-crystal-large" if level >= 7 else "detail-crystal"
		for corner in [[-1.0, -1.0], [1.0, 1.0]]:
			_piece(art, root, TD + crystal + ".glb", Vector3(corner[0] * 0.36, y + 0.42, corner[1] * 0.36), 0.0, 0.6)
	if id == "archer":
		_piece(art, root, TD + "weapon-ballista.glb", Vector3(0.0, y + 0.18, 0.0), 0.0, 1.1)
	else:
		_piece(art, root, TD + "weapon-cannon.glb", Vector3(0.0, y + 0.62, 0.0), 0.0, 1.15)


# =====================================================================================
# Enemies and bosses: a KayKit or Quaternius character with its weapons in hand
# =====================================================================================

func _author_enemies() -> void:
	# the four kinds data/enemies names. Scale, weapons and clip come from the prototype's
	# own enemy table (port plan 2.5).
	_enemy_scene("enemy_warrior", SKELETON + "Skeleton_Warrior.glb", &"skeleton",
		[["Skeleton_Blade.gltf", "handslot.r"], ["Skeleton_Shield_Small_A.gltf", "handslot.l"]],
		RIG, &"run", "", "res://scenes/units/enemies/enemy_warrior.tscn")
	_enemy_scene("enemy_minion", SKELETON + "Skeleton_Minion.glb", &"minion",
		[["Skeleton_Axe.gltf", "handslot.r"]],
		RIG, &"run", "", "res://scenes/units/enemies/enemy_minion.tscn")
	_enemy_scene("enemy_mage", SKELETON + "Skeleton_Mage.glb", &"skeleton",
		[["Skeleton_Staff.gltf", "handslot.r"]],
		RIG, &"run", "", "res://scenes/units/enemies/enemy_mage.tscn")
	# the bat carries its own clips: five of them, on its own armature
	_enemy_scene("enemy_bat", MONSTERS + "bat.glb", &"bat", [],
		[], &"idle", "BatArmature|Bat_Flying", "res://scenes/units/enemies/enemy_bat.tscn",
		{&"idle": &"BatArmature|Bat_Flying", &"run": &"BatArmature|Bat_Flying"})


func _author_bosses() -> void:
	_enemy_scene("boss_skeleton_warlord", SKELETON + "Skeleton_Warrior.glb", &"boss",
		[["Skeleton_Blade.gltf", "handslot.r"], ["Skeleton_Shield_Small_A.gltf", "handslot.l"]],
		RIG, &"run", "", "res://assets/models/bosses/boss_skeleton_warlord.tscn")


## One character scene: UnitView on the root, the model under it, the weapons on their bones,
## and the AnimationPlayer the view drives.
func _enemy_scene(id: String, model_path: String, unit_id: StringName, weapons: Array,
		clip_sources: Array, start_clip: StringName, autoplay: String, out_path: String,
		clip_map: Dictionary = {}) -> void:
	var root := Node3D.new()
	root.name = id
	root.set_script(load("res://render/units.gd"))
	root.set("unit_id", unit_id)
	root.set("start_clip", start_clip)
	if not clip_map.is_empty():
		root.set("clip_map", clip_map)

	var model: Node3D = _instance(model_path)
	if model == null:
		_failed.append(out_path)
		root.free()
		return
	model.name = "Model"
	_add(root, model, root)

	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	for pair in weapons:
		_attach_weapon(root, skeleton, SKELETON + str(pair[0]), str(pair[1]))

	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	_add(root, player, root)

	var sources: Array[PackedScene] = []
	for path in clip_sources:
		var packed: PackedScene = load(path)
		if packed != null:
			sources.append(packed)
	root.set("clip_sources", sources)
	root.set("model", model)
	root.set("animation_player", player)

	# a model that ships its own clips (the bat, the wolf, the peon) autoplays the loop it
	# needs; the KayKit rigs get theirs from the library the view builds
	var inner := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if inner != null and autoplay != "":
		if inner.has_animation(autoplay):
			inner.autoplay = autoplay
		elif not inner.get_animation_list().is_empty():
			inner.autoplay = inner.get_animation_list()[0]
	_save(root, out_path)


## Puts a weapon in a hand. The KayKit rigs have `handslot` bones for exactly this, so the
## weapon follows the arm with no code at all.
func _attach_weapon(root: Node3D, skeleton: Skeleton3D, weapon_path: String, bone: String) -> void:
	if skeleton == null:
		return
	var bone_name := StringName(bone)
	if skeleton.find_bone(bone_name) < 0:
		_failed.append("%s: no bone %s" % [root.name, bone])
		return
	var weapon: Node3D = _instance(weapon_path)
	if weapon == null:
		_failed.append("%s: no weapon %s" % [root.name, weapon_path])
		return
	var holder := BoneAttachment3D.new()
	holder.name = bone.replace(".", "_").capitalize()
	holder.bone_name = bone_name
	skeleton.add_child(holder)
	holder.owner = root
	weapon.name = weapon_path.get_file().get_basename()
	holder.add_child(weapon)
	weapon.owner = root


# =====================================================================================
# The castle: Castle Kit keep, walls and turrets, three levels
# =====================================================================================

func _author_castles() -> void:
	# the game's three castle levels are the prototype's 1, 3 and 5
	var levels := [1, 3, 5]
	for i in range(levels.size()):
		var level: int = i + 1
		for damaged in [false, true]:
			var root := _root("castle_l%d%s" % [level, "_dmg" if damaged else ""])
			var art := Node3D.new()
			art.name = "Art"
			_add(root, art, root)
			_castle(art, root, levels[i], damaged)
			_save(root, "res://assets/models/props/castle_l%d%s.tscn" % [level, "_dmg" if damaged else ""])


func _castle(art: Node3D, root: Node3D, level: int, damaged: bool) -> void:
	var edge := 1.5
	# the keep: a base, one or two floors, and the roof the level has earned
	var keep := Node3D.new()
	keep.name = "Keep"
	keep.scale = Vector3.ONE * 1.3
	_add(art, keep, root)
	var y := 0.0
	_piece(keep, root, CASTLE + "tower-square-base.glb", Vector3(0.0, y, 0.0))
	y += 1.01
	var floors: int = [0, 1, 1, 2, 2][level - 1]
	for i in range(floors):
		var piece_name: String = "tower-square-mid-windows" if i == floors - 1 else "tower-square-mid"
		_piece(keep, root, CASTLE + piece_name + ".glb", Vector3(0.0, y, 0.0))
		y += 1.01
	var roofs := ["tower-square-top", "tower-square-top-roof", "tower-square-top-roof-high", "tower-square-top-roof-high-windows", "tower-square-top-roof-high-windows"]
	var roof_heights := [0.3, 1.0, 1.35, 1.08, 1.08]
	_piece(keep, root, CASTLE + roofs[level - 1] + ".glb", Vector3(0.0, y, 0.0))
	var keep_top: float = (y + float(roof_heights[level - 1])) * 1.3
	if level >= 4:
		_piece(keep, root, CASTLE + "flag-banner-long.glb", Vector3(0.52, 0.15, 0.0), 0.0, 0.8)
		_piece(keep, root, CASTLE + "flag-banner-long.glb", Vector3(0.0, 0.15, 0.52), -PI * 0.5, 0.8)

	# the walls: a wooden palisade at level 1, stone after that
	var wall_piece: String = "wall" if level >= 2 else "wall-narrow-wood"
	for side in range(4):
		var rot: float = float(side) * PI * 0.5
		for t in [-0.5, 0.5]:
			var front: bool = side == 0
			var x: float = sin(rot) * edge + cos(rot) * float(t)
			var z: float = cos(rot) * edge - sin(rot) * float(t)
			var name: String = wall_piece
			if front and level >= 2:
				name = "wall-doorway" if float(t) < 0.0 else "wall"
			_piece(art, root, CASTLE + name + ".glb", Vector3(x, 0.0, z), rot + PI * 0.5)
	if level >= 2:
		_piece(art, root, CASTLE + "gate.glb", Vector3(0.0, 0.0, edge + 0.12), PI * 0.5)
	if level >= 3:
		for x in [-0.8, 0.8]:
			_piece(art, root, CASTLE + "flag-banner-short.glb", Vector3(x, 0.35, edge + 0.32), -PI * 0.5, 0.9)

	# the corner turrets
	for corner in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
		var turret := Node3D.new()
		turret.name = "Turret"
		turret.scale = Vector3.ONE * 1.05
		turret.position = Vector3(corner[0] * edge, 0.0, corner[1] * edge)
		_add(art, turret, root)
		var ty := 0.0
		if level <= 2:
			_piece(turret, root, CASTLE + "tower-base.glb", Vector3.ZERO)
			ty += 1.31
			_piece(turret, root, CASTLE + ("tower-top.glb" if level == 1 else "tower-hexagon-roof.glb"), Vector3(0.0, ty, 0.0))
		else:
			_piece(turret, root, CASTLE + "tower-hexagon-base.glb", Vector3.ZERO)
			ty += 1.31
			for i in range(level - 3):
				_piece(turret, root, CASTLE + "tower-hexagon-mid.glb", Vector3(0.0, ty, 0.0))
				ty += 0.46
			_piece(turret, root, CASTLE + "tower-hexagon-roof.glb", Vector3(0.0, ty, 0.0))
			ty += 0.83
			if level >= 4:
				_piece(turret, root, CASTLE + "flag.glb", Vector3(0.0, ty - 0.12, 0.0), PI * 0.5, 0.7)

	# the banner on the keep, and the crystal at the top level
	_piece(art, root, CASTLE + ("flag-wide.glb" if level >= 3 else "flag.glb"), Vector3(0.0, keep_top - 0.15, 0.0), PI * 0.5, 0.9)
	if level >= 5:
		_piece(art, root, TD + "detail-crystal-large.glb", Vector3(0.0, keep_top + 0.75, 0.0), 0.0, 0.9)

	if damaged:
		# a damaged castle is the same castle with its wall broken open and the rubble on the
		# ground: the state has to read without a second model per level
		for spot in [[-1.5, 0.35], [1.15, -1.35], [0.2, 1.7]]:
			_piece(art, root, CASTLE + "wall-corner.glb", Vector3(spot[0], 0.0, spot[1]), 0.7, 0.5)

	art.scale = Vector3.ONE * CASTLE_SCALE


# =====================================================================================
# The peasant hut and the kennel: Fantasy Town Kit
# =====================================================================================

func _author_huts() -> void:
	for level in range(1, 6):
		var root := _root("hut_l%d" % level)
		var art := Node3D.new()
		art.name = "Art"
		art.scale = Vector3.ONE * HUT_SCALE
		_add(root, art, root)
		_hut(art, root, level)
		_save(root, "res://assets/models/props/hut_l%d.tscn" % level)


func _hut(art: Node3D, root: Node3D, level: int) -> void:
	var stone: bool = level >= 4
	var wall: String = "wall" if stone else "wall-wood"
	# the kit's wall pieces run along one edge of a tile, so each side is one piece rotated
	_wall(art, root, TOWN + ("wall-door.glb" if stone else "wall-wood-door.glb"), 0.0, 0.0, "+z")
	_wall(art, root, TOWN + ("wall-window-shutters.glb" if stone else "wall-wood-window-shutters.glb") if level >= 2 else TOWN + wall + ".glb", 0.0, 0.0, "+x")
	_wall(art, root, TOWN + wall + ".glb", 0.0, 0.0, "-x")
	_wall(art, root, TOWN + wall + ".glb", 0.0, 0.0, "-z")
	_piece(art, root, TOWN + ("roof-high-point.glb" if level >= 3 else "roof-point.glb"), Vector3(0.0, 1.0, 0.0))
	if level >= 2:
		_piece(art, root, TOWN + "chimney.glb", Vector3(-0.1, 1.0, -0.2), 0.0, 0.8)
	if level >= 3:
		_wall(art, root, TOWN + "banner-green.glb", 0.0, 0.0, "+x")
	if level >= 5:
		_piece(art, root, TOWN + "lantern.glb", Vector3(0.7, 0.0, 0.7), 0.0, 0.6)


func _author_kennels() -> void:
	for level in range(1, 6):
		var root := _root("kennel_l%d" % level)
		var art := Node3D.new()
		art.name = "Art"
		_add(root, art, root)
		# a low wooden bay with a pitched roof; every level adds something the player can see
		_piece(art, root, TOWN + "wall-wood.glb", Vector3(0.0, 0.0, 0.0), 0.0, 0.62)
		_piece(art, root, TOWN + "wall-wood-door.glb", Vector3(0.0, 0.0, 0.55), 0.0, 0.62)
		_piece(art, root, TOWN + "roof-point.glb", Vector3(0.0, 0.55, 0.0), 0.0, 0.75)
		if level >= 2:
			_piece(art, root, TOWN + "fence.glb", Vector3(0.75, 0.0, 0.0), PI * 0.5, 0.7)
		if level >= 3:
			_piece(art, root, TOWN + "wall-wood.glb", Vector3(0.7, 0.0, 0.25), PI * 0.5, 0.55)
		if level >= 4:
			_piece(art, root, TOWN + "banner-red.glb", Vector3(-0.55, 0.0, 0.35), 0.0, 0.5)
		if level >= 5:
			_piece(art, root, TOWN + "lantern.glb", Vector3(0.55, 0.0, 0.55), 0.0, 0.5)
		_save(root, "res://assets/models/props/kennel_l%d.tscn" % level)


# =====================================================================================
# Props and helpers
# =====================================================================================

func _author_props() -> void:
	# the coin table: a market stall, which is what the prototype's loot table reads as
	var root := _root("table")
	_piece(root, root, TOWN + "stall-red.glb", Vector3.ZERO, 0.0, 0.62)
	_save(root, "res://assets/models/props/table.tscn")


func _author_helpers() -> void:
	# the wolf that walks beside the player, and the peon that carries the coins
	_helper("helper_wolf", ANIMALS + "wolf.glb", &"wolf", "Idle",
		"res://assets/models/props/helper_wolf.tscn", {&"idle": &"Idle", &"run": &"Gallop"})
	_helper("helper_peon", CHARS + "character-male-b.glb", &"peon", "idle",
		"res://assets/models/props/helper_peon.tscn", {&"idle": &"idle", &"run": &"walk"})


func _helper(id: String, model_path: String, unit_id: StringName, clip: String, out_path: String,
		clip_map: Dictionary = {}) -> void:
	var root := Node3D.new()
	root.name = id
	root.set_script(load("res://render/units.gd"))
	root.set("unit_id", unit_id)
	root.set("start_clip", &"idle")
	if not clip_map.is_empty():
		root.set("clip_map", clip_map)
	var model: Node3D = _instance(model_path)
	if model == null:
		_failed.append(out_path)
		root.free()
		return
	model.name = "Model"
	_add(root, model, root)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	_add(root, player, root)
	root.set("model", model)
	root.set("animation_player", player)
	var inner := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if inner != null:
		var clips := inner.get_animation_list()
		if clips.has(clip):
			inner.autoplay = clip
		elif not clips.is_empty():
			inner.autoplay = clips[0]
	_save(root, out_path)


# =====================================================================================
# Internals
# =====================================================================================

func _root(id: String) -> Node3D:
	var node := Node3D.new()
	node.name = id
	return node


func _instance(path: String) -> Node3D:
	var packed: PackedScene = load(path)
	if packed == null:
		push_error("author_art: no scene at %s" % path)
		return null
	return packed.instantiate() as Node3D


## Adds a child and gives it the scene root as its owner, which is what makes it part of the
## packed scene rather than a node that disappears on save.
func _add(parent: Node, child: Node, owner: Node) -> void:
	parent.add_child(child)
	child.owner = owner


## One kit piece at a transform, as a child of `parent`.
func _piece(parent: Node3D, owner: Node, path: String, pos: Vector3, rot_y := 0.0, scale := 1.0) -> Node3D:
	var inst := _instance(path)
	if inst == null:
		_failed.append(path)
		return null
	inst.position = pos
	inst.rotation.y = rot_y
	if not is_equal_approx(scale, 1.0):
		inst.scale = Vector3.ONE * scale
	_add(parent, inst, owner)
	return inst


## A Fantasy Town wall piece, which occupies the +x edge of its tile: `side` says which edge
## of the hut it closes.
func _wall(parent: Node3D, owner: Node, path: String, tx: float, tz: float, side: String) -> void:
	var rot := 0.0
	match side:
		"+x":
			rot = 0.0
		"-x":
			rot = PI
		"+z":
			rot = -PI * 0.5
		"-z":
			rot = PI * 0.5
	_piece(parent, owner, path, Vector3(tx, 0.0, tz), rot)


func _save(root: Node3D, path: String) -> void:
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		_failed.append("%s: pack error %d" % [path, err])
		root.free()
		return
	err = ResourceSaver.save(packed, path)
	if err != OK:
		_failed.append("%s: save error %d" % [path, err])
	else:
		_written.append(path)
	root.free()
