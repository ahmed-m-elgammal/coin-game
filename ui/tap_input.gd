class_name TapInput
extends Control
## Turns a tap on the board into the build intent (T6.5, port plan 3.2).
##
## Standing on a 0.85 tile plot while skeletons push you is the least pleasant input in the
## game, so a tap on a plot walks the hero there and the standing rule pays for it. The tap is
## matched to a plot within `MAGNET_PX` of the finger, because a thumb on a 6 inch screen does
## not land on a 0.85 tile: the plot it was aiming at is the one under the nearest finger, and
## the plot's own screen position is what decides, not the ground point under the tap.
##
## The tap itself arrives from `TouchStick.tapped`, so there is one press path for the stick
## and the board and a drag never becomes a tap. Nothing here writes state: the intent goes to
## `Game.tap_pad` like every other screen's (agents.md 3).

## A thumb's aim error, in pixels. A tap further than this from every plot is a tap on the
## ground and does nothing.
const MAGNET_PX := 44.0

## Set by the scene, or read from the viewport when it is not.
@export var camera: Camera3D

## How many taps this control has acted on. A test reads it.
var taps: int = 0

var _stick: TouchStick = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_find_stick()


func _find_stick() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for sibling in parent.get_children():
		if sibling is TouchStick:
			_stick = sibling as TouchStick
			_stick.tapped.connect(_on_tapped)
			return


## True when a tap may build: a run is live and no screen is on top of the board.
func can_tap() -> bool:
	var game := get_node_or_null("/root/Game")
	if game == null or game.state == null or game.state.over:
		return false
	return not UiState.modal_open


## The open plot nearest the tap, or null when the tap was on the ground.
func nearest_pad(at: Vector2) -> SimState.PadState:
	var cam := _camera()
	var game := get_node_or_null("/root/Game")
	if cam == null or game == null or game.state == null:
		return null
	var best: SimState.PadState = null
	var best_d: float = MAGNET_PX
	for pad in game.state.pads:
		if not pad.active or pad.done:
			continue
		var screen: Vector2 = cam.unproject_position(Vector3(pad.x, 0.0, pad.y))
		var d: float = screen.distance_to(at)
		if d <= best_d:
			best_d = d
			best = pad
	return best


func _camera() -> Camera3D:
	if camera != null and is_instance_valid(camera):
		return camera
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _on_tapped(at: Vector2) -> void:
	if not can_tap():
		return
	var pad := nearest_pad(at)
	if pad == null:
		return
	var game := get_node_or_null("/root/Game")
	if game == null or not game.tap_pad(pad.id):
		return
	taps += 1
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and game.state != null:
		sfx.haptic(game.state.bal.haptic_ms_tap)
