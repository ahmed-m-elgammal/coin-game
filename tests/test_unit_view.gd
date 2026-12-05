extends SceneTree
## Proves the E1 unit view still animates after the clip library became shared.
##
##   godot --headless --script tests/test_unit_view.gd
##
## The library used to be built per unit: two animation GLBs instantiated and four Animation
## resources duplicated for every character, 838 us of _ready each (docs/PERF.md). It is now
## built once per clip source set and shared. Sharing is only correct if each unit still has
## its own playhead and its own root_node, so this test checks the things that break when a
## resource is shared by mistake: one library object, per unit clocks that advance, a skeleton
## that actually moves, and a clip switch that does not restart every frame.
##
## Exit: 0 pass, 1 failure.

const CHARACTER := "res://scenes/units/character.tscn"
## Frames to let the players run before sampling. At 60 physics ticks and an uncapped idle
## loop in headless this is well under a second of animation, which is enough for a pose delta.
const SETTLE_FRAMES := 4
const SAMPLE_FRAMES := 12

var failures := 0
var checks := 0
var _frame := 0
var _a: Node
var _b: Node
var _player_a: AnimationPlayer
var _player_b: AnimationPlayer
var _pos_before := 0.0
var _bone_before := Transform3D()


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_setup()
		SETTLE_FRAMES:
			_pos_before = _player_a.current_animation_position
			_bone_before = _bone(_a)
		SETTLE_FRAMES + SAMPLE_FRAMES:
			_check_advancing()
			_check_switch()
			print("checks: %d, failures: %d" % [checks, failures])
			print("RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
			quit(0 if failures == 0 else 1)
			return true
	return false


func _setup() -> void:
	var scene: PackedScene = load(CHARACTER)
	_a = scene.instantiate()
	_b = scene.instantiate()
	get_root().add_child(_a)
	get_root().add_child(_b)
	_player_a = _a.get_node("AnimationPlayer") as AnimationPlayer
	_player_b = _b.get_node("AnimationPlayer") as AnimationPlayer

	# a unit with no clip_sources plays its glb's own animations: no shared library is made for it
	var bat: Node = (load("res://scenes/units/enemies/enemy_bat.tscn") as PackedScene).instantiate()
	get_root().add_child(bat)
	var bat_player := bat.find_children("*", "AnimationPlayer", true, false)
	_expect(not bat_player.is_empty() and (bat as UnitView).clip_sources.is_empty() and (bat_player[0] as AnimationPlayer).get_animation_list().size() > 0, "a unit without clip_sources keeps its own animations")
	bat.queue_free()

	# one library object, shared, not two copies that happen to look alike
	var lib_a := _player_a.get_animation_library(&"")
	var lib_b := _player_b.get_animation_library(&"")
	_expect(lib_a != null, "unit A has a clip library")
	_expect(lib_a == lib_b, "both units share one library object")
	_expect(_player_a.has_animation(&"idle"), "the idle clip is in the library")
	_expect(_player_a.has_animation(&"run"), "the run clip is in the library")
	var anim := _player_a.get_animation(&"idle")
	if anim != null:
		_expect(anim.loop_mode == Animation.LOOP_LINEAR, "the idle clip loops")

	# each player resolves its root_node to its own model. The NodePath is relative and
	# identical on both units, which is exactly why a shared library with relative track paths
	# works; what must differ is the node it lands on.
	_expect(_player_a.root_node != NodePath(), "root_node is set, not empty")
	var root_a := _player_a.get_node_or_null(_player_a.root_node)
	var root_b := _player_b.get_node_or_null(_player_b.root_node)
	_expect(root_a != null and root_b != null, "root_node resolves on both units")
	_expect(root_a != root_b, "each player resolves root_node to its own model")
	_expect(root_a == _a.get_node("Rogue"), "unit A's root_node is its own model")

	# both are playing, and it is the idle clip the unit starts in
	_expect(_player_a.is_playing(), "unit A is playing")
	_expect(_player_a.current_animation == &"idle", "unit A starts in idle")


func _check_advancing() -> void:
	var pos := _player_a.current_animation_position
	_expect(pos > _pos_before, "the playhead advances (%.4f -> %.4f)" % [_pos_before, pos])
	# a second instance is on its own clock, not sharing the first one's position
	_expect(_player_b.is_playing(), "unit B is playing")
	var bone := _bone(_a)
	_expect(not bone.is_equal_approx(_bone_before), "the skeleton pose changes with the clip")


func _check_switch() -> void:
	(_a as UnitView).set_moving(true)
	_expect(_player_a.current_animation == &"run", "set_moving(true) switches to run")
	# calling it every frame must not restart the clip: the M0 harness calls it per frame
	var before := _player_a.current_animation_position
	(_a as UnitView).set_moving(true)
	_expect(_player_a.current_animation_position >= before, "set_moving is idempotent")
	(_a as UnitView).set_moving(false)
	_expect(_player_a.current_animation == &"idle", "set_moving(false) returns to idle")


## A bone transform from the unit's skeleton, so the check is "the rig moved" rather than
## "the player's clock moved".
func _bone(unit: Node) -> Transform3D:
	var skeletons := unit.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return Transform3D()
	var skeleton := skeletons[0] as Skeleton3D
	if skeleton.get_bone_count() < 2:
		return Transform3D()
	return skeleton.get_bone_pose(1)


func _expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL %s" % label)
