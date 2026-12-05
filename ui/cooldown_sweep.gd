class_name CooldownSweep
extends Control
## A clock-wipe over a button face: the dark wedge is the part of a cooldown still to run, and
## it shrinks clockwise from twelve o'clock until the button is ready. It is a view hook only:
## it owns no button and no timing, whoever has a cooldown calls `set_fraction` with the
## remaining share (1.0 just used, 0.0 ready) and parents this over the face.

const SHADE := Color(0.05, 0.04, 0.08, 0.55)
const EDGE := Color(1.0, 0.97, 0.88, 0.8)
const EDGE_WIDTH := 2.0
const ARC_STEP := 0.12

var fraction := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Remaining share of the cooldown, clamped 0..1. Redraws only when it moves.
func set_fraction(value: float) -> void:
	var f := clampf(value, 0.0, 1.0)
	if is_equal_approx(f, fraction):
		return
	fraction = f
	queue_redraw()


func _draw() -> void:
	if fraction <= 0.0:
		return
	var c := size * 0.5
	var r := size.length()  # past every corner, so the clip shapes the wedge to the face
	var start := -PI * 0.5
	var sweep := TAU * fraction
	# the remaining wedge runs clockwise from the hand to twelve o'clock
	var from := start + TAU - sweep
	var pts := PackedVector2Array([c])
	var a := 0.0
	while a < sweep:
		pts.append(c + Vector2(cos(from + a), sin(from + a)) * r)
		a += ARC_STEP
	pts.append(c + Vector2(cos(from + sweep), sin(from + sweep)) * r)
	draw_colored_polygon(pts, SHADE)
	draw_line(c, c + Vector2(cos(from), sin(from)) * r, EDGE, EDGE_WIDTH)
