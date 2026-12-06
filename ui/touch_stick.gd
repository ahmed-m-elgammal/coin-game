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
## How fast the ring comes up, and what it shows at rest. The prototype draws no stick until a
## finger lands, and the ring is a mark for the thumb rather than a thing standing on the screen.
## It used to stay at full alpha after the first drag, which left a 50% white circle painted on
## the field for the rest of the run. Now it is full alpha only while a thumb is down, a faint
## hint at 0.25 until the player has steered once (so a new player can find the control), and
## nothing at all after that. The base does not move, so the place a thumb learned is the place
## it comes back to.
const FADE_RATE := 8.0
const IDLE_ALPHA := 0.25
## The prototype's stick (`input.ts` `JOY_RADIUS`, `#joy` in `style.css`) is a 100 px circle
## in a 375 px wide window: a 3 px white edge at 50% over a 12% black, with a knob at 40% of
## the radius in white at 60%. The project's design width is 540, so every number here is the
## prototype's times 540 / 375.
const PROTOTYPE_SCALE := 540.0 / 375.0
const KNOB_SCALE := 0.4

## Keyboard steering for a desktop build: arrows and WASD, as physical keys so any layout works.
## It feeds the same `dir` and `moved` signal as a drag, and a drag in progress wins.
const KEYS_LEFT: Array[Key] = [KEY_LEFT, KEY_A]
const KEYS_RIGHT: Array[Key] = [KEY_RIGHT, KEY_D]
const KEYS_UP: Array[Key] = [KEY_UP, KEY_W]
const KEYS_DOWN: Array[Key] = [KEY_DOWN, KEY_S]

@export var radius := 50.0 * PROTOTYPE_SCALE
@export var ring_width := 3.0 * PROTOTYPE_SCALE
@export var base_color := Color(0.0, 0.0, 0.0, 0.12)
@export var ring_color := Color(1.0, 1.0, 1.0, 0.5)
@export var knob_color := Color(1.0, 1.0, 1.0, 0.3)

## The current stick vector. Read this instead of connecting the signal if a caller polls.
var dir := Vector2.ZERO

var _touch_index := -1
var _keys_held := false
var _active := false
## Has the player steered once yet? Until they have, the ring shows a faint hint at rest; after
## that, rest means nothing on screen.
var _seen := false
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
	_apply_keys()
	var want: float = 1.0 if _active else (IDLE_ALPHA if not _seen else 0.0)
	if is_equal_approx(_alpha, want):
		return
	_alpha = lerpf(_alpha, want, minf(1.0, delta * FADE_RATE))
	queue_redraw()


## The arrow and WASD vector, x right and y down like a drag, length at most 1.
func keys_vector() -> Vector2:
	var v := Vector2(
		float(_any_down(KEYS_RIGHT)) - float(_any_down(KEYS_LEFT)),
		float(_any_down(KEYS_DOWN)) - float(_any_down(KEYS_UP)))
	return v.normalized() if v != Vector2.ZERO else v


func _any_down(keys: Array[Key]) -> bool:
	for key in keys:
		if Input.is_physical_key_pressed(key):
			return true
	return false


## Steers from the keyboard when no finger or mouse drag is steering. The stick is only live
## on the board, and a held key is dropped to zero the moment a screen covers it.
func _apply_keys() -> void:
	if _active or UiState.modal_open:
		return
	var v := keys_vector()
	if v != Vector2.ZERO or _keys_held:
		_keys_held = v != Vector2.ZERO
		_set_dir(v)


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
	# the prototype's edge is a border inside the circle, so the stroke sits on the inside
	draw_arc(_base, radius - ring_width * 0.5, 0.0, TAU, 64, _tint(ring_color), ring_width, true)
	draw_circle(_knob, radius * KNOB_SCALE, _tint(knob_color))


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
		# the hint has done its job: from here on the ring only appears under a thumb
		_seen = true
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
	_base = rest_base(get_viewport_rect().size)
	_knob = _base
	queue_redraw()


## Where the base ring sits, for a test or a layout check.
func base_position() -> Vector2:
	return _base


## Where the ring rests. An upright phone is too narrow for the ring and the Build button side
## by side at the usual margin, so the ring tucks closer to the left edge there.
static func rest_base(size: Vector2) -> Vector2:
	var x := REST_MARGIN.x
	if size.x < 520.0:
		x = 50.0 * PROTOTYPE_SCALE + 8.0
	return Vector2(x, size.y - REST_MARGIN.y)


## The square the resting ring occupies for a viewport of `size`: the base at REST_MARGIN from
## the bottom left corner, and the ring's radius around it. A control that must not fight the
## thumb sits outside this box (T9.1's active button).
static func rest_zone(size: Vector2) -> Rect2:
	var r: float = 50.0 * PROTOTYPE_SCALE
	var base := rest_base(size)
	return Rect2(base - Vector2(r, r), Vector2(r, r) * 2.0)
