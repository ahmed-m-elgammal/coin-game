class_name TitleAmbience
extends Control
## Full-bleed light over the title's world: a warm top and bottom vignette so the logo and the
## Play button read on any ground, and slow golden motes drifting up through the board. It
## ignores taps and covers the whole viewport, notch included, because it is light, not UI.
##
## Drawing numbers only: counts, speeds, sizes and tints.

const MOTES := 26
const VIGNETTE_TOP := 0.34
const VIGNETTE_BOTTOM := 0.30
const TINT := Color(0.10, 0.06, 0.02)

var _t := 0.0
var _seeds: Array[Vector3] = []


func _ready() -> void:
	top_level = true
	# a top-level item is drawn over its siblings, but this is light under the UI
	z_index = -1
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in MOTES:
		_seeds.append(Vector3(rng.randf(), rng.randf(), rng.randf()))
	_fit()
	get_viewport().size_changed.connect(_fit)


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	_band(0.0, h * VIGNETTE_TOP, 0.62, 0.0, w)
	_band(h, h * (1.0 - VIGNETTE_BOTTOM), 0.70, 0.0, w)
	for s in _seeds:
		var speed := 0.018 + s.z * 0.03
		var y := fposmod(s.y - _t * speed, 1.0)
		var x := s.x + sin(_t * (0.4 + s.z) + s.y * 9.0) * 0.03
		var fade := sin(y * PI)
		var r := 1.6 + s.z * 2.6
		var p := Vector2(x * w, y * h)
		draw_circle(p, r * 2.2, Color(1.0, 0.86, 0.4, 0.10 * fade))
		draw_circle(p, r, Color(1.0, 0.93, 0.6, 0.65 * fade))


func _band(y_edge: float, y_end: float, alpha: float, x0: float, x1: float) -> void:
	var pts := PackedVector2Array([Vector2(x0, y_edge), Vector2(x1, y_edge), Vector2(x1, y_end), Vector2(x0, y_end)])
	var cols := PackedColorArray([Color(TINT, alpha), Color(TINT, alpha), Color(TINT, 0.0), Color(TINT, 0.0)])
	draw_polygon(pts, cols)
