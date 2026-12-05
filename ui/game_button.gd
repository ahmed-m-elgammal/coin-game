class_name GameButton
extends Button
## The chunky buttons of the front end: a rounded face with a darker lip under it that sinks
## when pressed, an outlined label, and an optional drawn mark (play arrow, gear). `cta`
## buttons are the big warm gold ones that breathe so the eye lands on them.
##
## Drawing numbers only: radii, lip depth, pulse rate and sizes. Words come through `Loc.key`.

enum Mark { NONE, PLAY, GEAR, BACK }

const GOLD := Color(1.0, 0.78, 0.2)
const GOLD_LIP := Color(0.72, 0.38, 0.05)
const GOLD_EDGE := Color(0.36, 0.16, 0.04)
const WOOD := Color(0.42, 0.26, 0.14)
const WOOD_LIP := Color(0.22, 0.12, 0.06)
const LIP := 7
const PULSE_RATE := 3.0

var mark: Mark = Mark.NONE
var cta := false
var _t := 0.0
var _face: Color = GOLD
var _lip: Color = GOLD_LIP
var _edge: Color = GOLD_EDGE


static func make(text_key: String, kind_cta: bool, size: int, mark_kind: Mark = Mark.NONE) -> GameButton:
	var b := GameButton.new()
	b.cta = kind_cta
	b.mark = mark_kind
	if text_key != "":
		UiKit.used_keys.append(text_key)
		b.text = Loc.key(text_key)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.88))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.97, 0.88))
	b.add_theme_color_override("font_outline_color", GOLD_EDGE if kind_cta else WOOD_LIP)
	b.add_theme_constant_override("outline_size", 8 if kind_cta else 5)
	if not kind_cta:
		b._face = WOOD
		b._lip = WOOD_LIP
		b._edge = WOOD_LIP
	b._restyle()
	return b


func _ready() -> void:
	pivot_offset = size * 0.5
	resized.connect(func(): pivot_offset = size * 0.5)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	set_process(cta)


func _process(delta: float) -> void:
	_t += delta
	var k := 1.0 + sin(_t * PULSE_RATE) * 0.025
	if not button_pressed:
		scale = Vector2(k, k)
	else:
		scale = Vector2.ONE


func _restyle() -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = _face if state != "pressed" else _face.darkened(0.12)
		box.border_color = _edge
		box.set_border_width_all(3)
		box.set_corner_radius_all(26 if cta else 18)
		box.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		box.shadow_size = 6
		box.shadow_offset = Vector2(0.0, 3.0)
		# the lip: extra bottom border in the dark tone, gone when pressed
		box.border_width_bottom = 3 if state == "pressed" else LIP
		box.content_margin_top = 8.0 + (LIP if state == "pressed" else 0.0) * 0.5
		box.content_margin_bottom = 8.0
		box.content_margin_left = 20.0
		box.content_margin_right = 20.0
		add_theme_stylebox_override(state, box)


func _draw() -> void:
	if mark == Mark.NONE:
		return
	var c := Vector2(size.x * 0.5, size.y * 0.5 - (0.0 if not button_pressed else -2.0))
	match mark:
		Mark.PLAY:
			var s := minf(size.y * 0.34, 22.0)
			# the arrow sits left of the word
			var font := get_theme_font("font")
			var fs := get_theme_font_size("font_size")
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var cx := size.x * 0.5 - tw * 0.5 - s * 1.3
			var pts := PackedVector2Array([Vector2(cx - s * 0.6, c.y - s), Vector2(cx + s, c.y), Vector2(cx - s * 0.6, c.y + s)])
			var shadow := PackedVector2Array()
			for p in pts:
				shadow.append(p + Vector2(0.0, 3.0))
			draw_colored_polygon(shadow, GOLD_EDGE)
			draw_colored_polygon(pts, Color(1.0, 0.97, 0.88))
		Mark.GEAR:
			var r := minf(size.x, size.y) * 0.26
			for i in 8:
				var a := TAU * i / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * r * 0.8, c + Vector2(cos(a), sin(a)) * r * 1.3, Color(1.0, 0.95, 0.82), r * 0.5)
			draw_circle(c, r, Color(1.0, 0.95, 0.82))
			draw_circle(c, r * 0.45, _face)
		Mark.BACK:
			var s2 := minf(size.y * 0.3, 14.0)
			var pts2 := PackedVector2Array([Vector2(c.x + s2 * 0.5, c.y - s2), Vector2(c.x - s2 * 0.7, c.y), Vector2(c.x + s2 * 0.5, c.y + s2)])
			draw_polyline(pts2, Color(1.0, 0.95, 0.82), 5.0)
