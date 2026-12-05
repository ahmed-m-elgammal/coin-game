class_name TouchStick
extends Control
## Drag anywhere on the screen to steer, with a base that stays where the player learned it is.
##
## The ring rests in the lower left third and never moves: a press anywhere becomes the origin
## of the drag, the knob shows the offset, and releasing snaps the knob home and emits zero, so
## there is no way to leave the unit walking. That is the fixed base the port plan asks for
## (3.2): a stick that jumps under the thumb has no place a thumb can learn, and the other
## thumb has a build button to hit.
##
## A press that lifts again without leaving the dead zone is a tap, not a drag, and is reported
## on `tapped` so a tap on a plot can build (T6.5). The stick does not decide what a tap means;
## `ui/tap_input.gd` does.
##
## Screen input only. This control knows nothing about the world: the camera turns the vector
## into a world direction (CameraRig.screen_to_world_dir), which is what makes the mapping
## correct at any camera yaw. Both touch and mouse are handled, so the same path is testable
## on a desktop build.

## Emitted whenever the stick vector changes. x right, y down, magnitude 0 to 1.
signal moved(dir: Vector2)
## Emitted when the finger lifts, after moved(Vector2.ZERO).
signal released
## Emitted instead of a drag when the press lifted without leaving the dead zone.
signal tapped(at: Vector2)

## Where the base ring rests, measured from the bottom left corner of the viewport.
const REST_MARGIN := Vector2(150.0, 150.0)
## Below this fraction of the radius the stick reads as zero, so a resting thumb cannot walk.
const DEAD_ZONE := 0.15
## How faint the ring is while nothing is touching it, and how fast it comes up.
const IDLE_ALPHA := 0.42
const FADE_RATE := 8.0

@export var radius := 90.0
@export var base_color := Color(0.06, 0.12, 0.05, 0.22)
@export var ring_color := Color(1.0, 1.0, 1.0, 0.55)
@export var knob_color := Color(1.0, 1.0, 1.0, 0.85)

## The current stick vector. Read this instead of connecting the signal if a caller polls.
var dir := Vector2.ZERO

var _touch_index := -1
var _active := false
var _dragged := false
var _base := Vector2.ZERO
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _alpha := IDLE_ALPHA


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_reset_rest)
	set_process(true)
	_reset_rest()


func _process(delta: float) -> void:
	# the stick belongs to the board: it is not on screen over a screen, and not before a run.
	# A drag that a screen interrupts is dropped rather than left steering the hero.
	var game := get_node_or_null("/root/Game")
	var live: bool = game != null and game.state != null and not game.state.over
	visible = live and not UiState.modal_open
	if not visible and _active:
		_active = false
		_touch_index = -1
		_set_dir(Vector2.ZERO)
		_reset_rest()
	var want: float = 1.0 if _active else IDLE_ALPHA
	if is_equal_approx(_alpha, want):
		return
	_alpha = lerpf(_alpha, want, minf(1.0, delta * FADE_RATE))
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if UiState.modal_open:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not _active:
			_begin(touch.index, touch.position)
			get_viewport().set_input_as_handled()
		elif not touch.pressed and _active and touch.index == _touch_index:
			_end(touch.position)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _active and drag.index == _touch_index:
			_update(drag.position)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var button := event as InputEventMouseButton
		if button.pressed and not _active:
			_begin(-1, button.position)
			get_viewport().set_input_as_handled()
		elif not button.pressed and _active and _touch_index == -1:
			_end(button.position)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _active and _touch_index == -1:
		_update((event as InputEventMouseMotion).position)


func _draw() -> void:
	draw_circle(_base, radius, _tint(base_color))
	draw_arc(_base, radius, 0.0, TAU, 64, _tint(ring_color), 2.0, true)
	draw_circle(_knob, radius * 0.42, _tint(knob_color))


func _tint(color: Color) -> Color:
	return Color(color.r, color.g, color.b, color.a * _alpha)


func _begin(index: int, at: Vector2) -> void:
	_touch_index = index
	_active = true
	_dragged = false
	_origin = at
	_knob = _base
	_set_dir(Vector2.ZERO)
	queue_redraw()


func _update(at: Vector2) -> void:
	var offset := at - _origin
	var length := offset.length()
	if length > radius:
		offset = offset.normalized() * radius
	_knob = _base + offset
	var value := offset / radius
	if value.length() < DEAD_ZONE:
		value = Vector2.ZERO
	else:
		_dragged = true
	_set_dir(value)
	queue_redraw()


func _end(at: Vector2) -> void:
	_active = false
	_touch_index = -1
	_set_dir(Vector2.ZERO)
	_reset_rest()
	released.emit()
	if not _dragged:
		tapped.emit(at)


func _set_dir(value: Vector2) -> void:
	if value == dir:
		return
	dir = value
	moved.emit(dir)


## The base is fixed: this only puts the knob back on it.
func _reset_rest() -> void:
	_base = Vector2(REST_MARGIN.x, get_viewport_rect().size.y - REST_MARGIN.y)
	_knob = _base
	queue_redraw()


## Where the base ring sits, for a test or a layout check.
func base_position() -> Vector2:
	return _base
