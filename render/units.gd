## UnitView: one animated character in the world.
##
## It owns the three things that go wrong when a GLB lands in a 3D game: the import scale (the
## prototype's numbers stay in one table, so an art change is one number and never a re-import,
## port plan 2.5 trap 11), the facing convention (the KayKit rigs face +Z, so the yaw is
## atan2(x, z)), and the clip (the rigs ship their animations in separate GLB libraries, so the
## clips are copied into this unit's AnimationPlayer at load).
##
## Nothing here reads the simulation, and nothing here holds a balance number.
class_name UnitView
extends Node3D

## Import scales from the prototype (port plan 2.5). Applied to the scene root, never to the
## imported file, so re-importing a GLB cannot change how big a unit is.
const SCALE := {
	&"rogue": 0.46,
	&"barbarian": 0.50,   # measured: 2.3978 tall at 1.0, so 1.20 in world units: the warden is the big one
	&"knight": 0.41,      # 2.4666 at 1.0, the widest shoulders of the four
	&"mage": 0.40,        # 3.0028 at 1.0, but the body is 2.4 of it: the hat rides over the rest
	&"hooded": 0.45,      # 2.2513 at 1.0, the rogue's hooded release
	&"ranger": 0.46,      # 2.2750 at 1.0 -> 1.05, the bow hero, Adventurers 2.0 (the same Rig_Medium bones)
	&"skeleton": 0.44,
	&"minion": 0.4,
	&"boss": 0.8,
	&"bat": 0.0016,   # the bat came from FBX in centimetres: 0.16 cm, not a typo
	# the Quaternius monsters, measured the same way: file height in the comment, the world
	# height it gives in the game, next to the skeleton's 0.44 (a skeleton is about 1.0 tall)
	&"burrower": 0.34,      # 2.985 at 1.0 -> 1.00
	&"golem": 0.31,         # 2.828 -> 0.88 at this scale, and the widest body in the cast
	&"harpy": 0.38,         # 2.745 -> 1.04
	&"hexer": 0.42,         # 2.601 -> 1.09
	&"leech": 0.38,         # 1.987 -> 0.76
	&"necromancer": 0.44,   # 3.101 -> 1.36, the tallest of the eight
	&"sapper": 0.33,        # 3.021 -> 1.00
	&"shieldbearer": 0.36,  # 3.209 -> 1.16
	&"wolf": 0.19,
	&"peon": 1.25,
	&"towers": 0.95,
	&"castle": 0.72,
}

## Clip name this unit plays -> the clip name inside the imported animation library.
const CLIPS := {
	&"run": &"Running_A",
	&"idle": &"Idle_A",
}

@export var unit_id: StringName = &"rogue"
## The clip this unit rests in. The hero rests in `idle`; an enemy walks in from the edge of
## the board, so its scene starts in `run` and the pool swaps to `idle` when it stops.
@export var start_clip: StringName = &"idle"
## The imported model, a child of this node. Scaled, never edited.
@export var model: Node3D
@export var animation_player: AnimationPlayer
## Animation library GLBs (the KayKit rigs ship them separately from the meshes).
@export var clip_sources: Array[PackedScene] = []
## Play-as name -> the clip's own name inside the model, for a model that carries its own
## animations instead of a KayKit clip library: the Quaternius monsters call the same two
## cycles `Run`/`Idle` and `Fast_Flying`/`Flying_Idle`. Empty means the model's clips are
## already named `run` and `idle`, which is what a copied library gives.
@export var clip_map: Dictionary = {}
## How fast the unit turns to face a new direction, in radians-ish per second at 60 fps.
@export var turn_rate := 14.0

var _moving := false


func _ready() -> void:
	if model != null:
		model.scale = Vector3.ONE * float(SCALE.get(unit_id, 1.0))
	_build_clips()
	_play(start_clip)


## Point a node at a world position, in the ground plane. The KayKit rigs face +Z, which is
## why the yaw is atan2(x, z) with no offset; a model that faces another way gets one passed in.
static func face_towards(node: Node3D, target: Vector3, yaw_offset := 0.0) -> void:
	var d := target - node.global_position
	d.y = 0.0
	if d.length_squared() < 1e-8:
		return
	node.rotation.y = atan2(d.x, d.z) + yaw_offset


## The same turn, eased, which is what the prototype does while walking (lerpAngle at dt * 14).
func face_towards_smooth(target: Vector3, delta: float) -> void:
	var d := target - global_position
	d.y = 0.0
	if d.length_squared() < 1e-8:
		return
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, delta * turn_rate))


## Swap between the run loop and the idle loop. Idempotent: calling it every frame is free.
func set_moving(moving: bool) -> void:
	if moving == _moving:
		return
	_moving = moving
	_play(&"run" if moving else &"idle")


func _play(clip: StringName) -> void:
	if animation_player == null:
		return
	var in_model: StringName = clip_map.get(clip, clip)
	if not animation_player.has_animation(in_model):
		return
	# a model that carries its own clips imports them unlooped: the run and idle cycles are
	# loops in the game whatever the file says
	if clip == &"run" or clip == &"idle":
		var anim := animation_player.get_animation(in_model)
		if anim != null and anim.loop_mode == Animation.LOOP_NONE:
			anim.loop_mode = Animation.LOOP_LINEAR
	animation_player.play(in_model)


## The one AnimationLibrary per clip source set, shared by every instance of that unit kind.
##
## Building the library per unit meant instantiating both animation GLBs and duplicating four
## Animation resources for every character: 838 us of _ready per unit, 84 ms to bring a wave
## of 90 on screen, and 8.85 MB of static memory (docs/PERF.md). The clips are read only at
## playback, so one copy per kind serves every instance, and the unit's own AnimationPlayer
## still owns its playhead and its root_node.
static var _libraries: Dictionary = {}


## Copies the clips this unit needs out of the animation library GLBs into one library, once
## per clip source set, and hands the shared copy to this unit's AnimationPlayer. Track paths
## in the library are relative to the library scene root ("Skeleton3D:bone"), so the player's
## root_node is pointed at this unit's model.
func _build_clips() -> void:
	if animation_player == null:
		return
	# no sources set: the model ships its own clips (the wolf, the peon, the bat). Nothing to
	# copy, but the player the scene points at is an empty one at the root, so adopt the model's
	# own player and drive that. An error is only for sources that were set and gave no clips
	# (_build_library).
	if clip_sources.is_empty():
		var own := _own_player()
		if own != null:
			animation_player = own
		return
	var key := _library_key()
	var library: AnimationLibrary = _libraries.get(key)
	if library == null:
		library = _build_library()
		if library == null:
			return
		_libraries[key] = library
	animation_player.add_animation_library(&"", library)
	if model != null:
		animation_player.root_node = animation_player.get_path_to(model)


## The AnimationPlayer inside the imported model, for a model that ships its own clips instead of
## a KayKit clip library. Its tracks are written against its own armature, so it plays as it is;
## the view only has to point at it and name a clip. Such a model names its cycles its own way,
## which is what clip_map is for.
func _own_player() -> AnimationPlayer:
	if model == null:
		return null
	var own := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if own == null or own.get_animation_list().is_empty():
		return null
	return own


## Identifies the clip source set. Two units built from the same GLBs and the same armature share
## a library; a unit with no clip sources gets none. The armature is part of the key because the
## tracks are re-pointed at it (see `_retarget`).
func _library_key() -> String:
	var paths: PackedStringArray = []
	for source in clip_sources:
		paths.append(source.resource_path if source != null else "")
	paths.append("skel=" + _skeleton_path())
	return "|".join(paths)


## Where this unit's skeleton sits under its model ("Rig/Skeleton3D"), the prefix every retargeted
## track path takes. Empty when the model has no skeleton.
func _skeleton_path() -> String:
	if model == null:
		return ""
	var skel := _find_skeleton(model)
	if skel == null:
		return ""
	return String(model.get_path_to(skel))


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


## A clip library writes its tracks against its own armature ("Rig_Medium/Skeleton3D:hips"). A
## body from another KayKit release names that armature differently ("Rig/Skeleton3D"), and the
## pack ships its own meshes with no clips at all, so each track is re-pointed at this unit's
## skeleton and bound by bone name. Nothing else is retargeted: the rigs share their bone names,
## and a clip for a bone the body does not have simply drives nothing.
func _retarget(anim: Animation, skel_path: String) -> void:
	if skel_path.is_empty():
		return
	for t in range(anim.get_track_count()):
		var path := String(anim.track_get_path(t))
		var colon := path.find(":")
		if colon < 0:
			continue
		anim.track_set_path(t, NodePath(skel_path + path.substr(colon)))


func _build_library() -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var skel_path := _skeleton_path()
	for source in clip_sources:
		if source == null:
			continue
		var holder := source.instantiate()
		var source_player := holder.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if source_player == null:
			push_error("UnitView: %s has no AnimationPlayer" % source.resource_path)
			holder.free()
			continue
		for play_as: StringName in CLIPS:
			var clip_in_source: StringName = CLIPS[play_as]
			if not source_player.has_animation(clip_in_source):
				continue
			var anim := source_player.get_animation(clip_in_source).duplicate() as Animation
			anim.loop_mode = Animation.LOOP_LINEAR
			_retarget(anim, skel_path)
			library.add_animation(play_as, anim)
		holder.free()
	if library.get_animation_list().is_empty():
		push_error("UnitView: no clips found in the configured clip_sources")
		return null
	return library
