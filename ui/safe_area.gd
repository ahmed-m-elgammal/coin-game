class_name SafeArea
extends MarginContainer
## The part of the screen the game may draw in: the display's safe area on a phone, and a
## small margin everywhere else (docs/ARCHITECTURE.md 11, port plan 3.2).
##
## Every screen sits inside this node, so a notch cannot cover the wave counter and a gesture
## bar cannot cover the build button. The insets are recomputed when the viewport changes and
## never per frame: a margin that is recomputed every frame is a layout pass every frame.
##
## The safe rectangle arrives in screen pixels and the viewport may be scaled differently, so
## the insets are scaled with it. On a device that reports no notch the result is the floor,
## which is what keeps the HUD off the bezel on the web build too.

## Desktop and web: a little air, no notch to dodge.
const MIN_MARGIN := 12.0
## A phone: the worst notch on a device shipping today is about this deep (port plan 3.2).
const MOBILE_MIN := 48.0

var _override_safe: Rect2i = Rect2i()
var _override_screen: Vector2i = Vector2i.ZERO
var _has_override: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_apply)
	_apply()


## The insets in pixels: left, top, right, bottom. A test reads this instead of the margins.
func insets() -> Dictionary:
	return {
		"left": get_theme_constant("margin_left"),
		"top": get_theme_constant("margin_top"),
		"right": get_theme_constant("margin_right"),
		"bottom": get_theme_constant("margin_bottom"),
	}


## Apply a safe rectangle given in screen pixels. Public so a test can stand in for a notch
## without a device, and so the tool that takes the screenshots can draw one.
func apply_safe_rect(safe: Rect2i, screen: Vector2i) -> void:
	var viewport: Vector2 = get_viewport_rect().size
	var sx: float = viewport.x / maxf(1.0, float(screen.x))
	var sy: float = viewport.y / maxf(1.0, float(screen.y))
	# a phone's notch and gesture bar sit on the long edges' ends: the sides in landscape, the
	# top and bottom in portrait. The floor is the deep one on that axis and the small one on
	# the other, so a landscape phone does not lose 48 px of a 375 px height to a notch that is
	# not there.
	var landscape: bool = viewport.x >= viewport.y
	var deep: float = MOBILE_MIN if OS.has_feature("mobile") else MIN_MARGIN
	var floor_x: float = deep if landscape else MIN_MARGIN
	var floor_y: float = MIN_MARGIN if landscape else deep
	var right_px: int = screen.x - (safe.position.x + safe.size.x)
	var bottom_px: int = screen.y - (safe.position.y + safe.size.y)
	add_theme_constant_override("margin_left", int(maxf(float(safe.position.x) * sx, floor_x)))
	add_theme_constant_override("margin_top", int(maxf(float(safe.position.y) * sy, floor_y)))
	add_theme_constant_override("margin_right", int(maxf(float(right_px) * sx, floor_x)))
	add_theme_constant_override("margin_bottom", int(maxf(float(bottom_px) * sy, floor_y)))


## Use a fixed safe rectangle from now on. Test and screenshot tools only.
func use_insets(safe: Rect2i, screen: Vector2i) -> void:
	_has_override = true
	_override_safe = safe
	_override_screen = screen
	apply_safe_rect(safe, screen)


func clear_insets() -> void:
	_has_override = false
	_apply()


func _apply() -> void:
	if _has_override:
		apply_safe_rect(_override_safe, _override_screen)
		return
	var screen: Vector2i = DisplayServer.window_get_size()
	if screen.x <= 0 or screen.y <= 0:
		screen = Vector2i(get_viewport_rect().size)
	apply_safe_rect(DisplayServer.get_display_safe_area(), screen)
