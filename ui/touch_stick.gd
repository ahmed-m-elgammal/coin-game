## TouchStick: drag anywhere on the screen to steer, with the base always visible.
##
## The base ring rests at a fixed spot so the player can see where the stick lives; a press
## anywhere moves it under the thumb and the knob follows inside `radius` pixels. Releasing
## snaps the base back to rest and emits zero, so there is no way to leave the unit walking.
##
## Screen input only. This control knows nothing about the world: the camera turns the vector
## into a world direction (CameraRig.screen_to_world_dir), which is what makes the mapping
## correct at any camera yaw. Both touch and mouse are handled, so the same path is testable
## on a desktop build.
class_name TouchStick
extends Control

## Emitted whenever the stick vector changes. x right, y down, magnitude 0 to 1.
signal moved(dir: Vector2)
## Emitted when the finger lifts, after moved(Vector2.ZERO).
signal released

## Where the base ring rests, measured from the bottom left corner of the viewport.
const REST_MARGIN := Vector2(150.0, 150.0)
## Below this fraction of the radius the stick reads as zero, so a resting thumb cannot walk.
const DEAD_ZONE := 0.15

@export var radius := 90.0
@export var base_color := Color(0.06, 0.12, 0.05, 0.22)
@export var ring_color := Color(1.0, 1.0, 1.0, 0.55)
@export var knob_color := Color(1.0, 1.0, 1.0, 0.85)

## The current stick vector. Read this instead of connecting the signal if a caller polls.
var dir := Vector2.ZERO

var _touch_index := -1
var _active := false
var _base := Vector2.ZERO
var _knob := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_reset_rest)
	_reset_rest()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not _active:
			_begin(touch.index, touch.position)
			get_viewport().set_input_as_handled()
		elif not touch.pressed and _active and touch.index == _touch_index:
			_end()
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
			_end()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _active and _touch_index == -1:
		_update((event as InputEventMouseMotion).position)


func _draw() -> void:
	draw_circle(_base, radius, base_color)
	draw_arc(_base, radius, 0.0, TAU, 64, ring_color, 2.0, true)
	draw_circle(_knob, radius * 0.42, knob_color)


func _begin(index: int, at: Vector2) -> void:
	_touch_index = index
	_active = true
	_base = at
	_knob = at
	_set_dir(Vector2.ZERO)
	queue_redraw()


func _update(at: Vector2) -> void:
	var offset := at - _base
	if offset.length() > radius:
		offset = offset.normalized() * radius
	_knob = _base + offset
	var value := offset / radius
	if value.length() < DEAD_ZONE:
		value = Vector2.ZERO
	_set_dir(value)
	queue_redraw()


func _end() -> void:
	_active = false
	_touch_index = -1
	_set_dir(Vector2.ZERO)
	_reset_rest()
	released.emit()


func _set_dir(value: Vector2) -> void:
	if value == dir:
		return
	dir = value
	moved.emit(dir)


func _reset_rest() -> void:
	_base = Vector2(REST_MARGIN.x, get_viewport_rect().size.y - REST_MARGIN.y)
	_knob = _base
	queue_redraw()
