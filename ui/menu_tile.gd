class_name MenuTile
extends Button
## A chunky icon tile with its word under it, the way the lobby's side and bottom menus are
## drawn. A tile either opens something real, or it is locked: dimmed, a lock on its face and
## a "Soon" tag, not pressable and not animated, so nothing that does nothing looks like a
## button. Icons are drawn from shapes, because the icon set is placeholder chips.
##
## Drawing numbers only: sizes, radii and tints.

enum Icon { GIFT, CALENDAR, TROPHY, SHOP, CARDS, UPGRADE, HEROES, BESTIARY }

const WOOD := Color("#18202E")
const WOOD_LIGHT := Color("#222C3D")
const WOOD_DARK := Color("#0A0E16")
const CREAM := Color("#FFF6E2")
const GOLD := Color("#FFC94A")
const RED := Color("#D8433A")
const BLUE := Color("#4A86E8")
const GREEN := Color("#57B14A")
const TILE := 58.0
const CAPTION := 12

var glyph: Icon = Icon.GIFT
var locked := false
var _caption := ""
var _soon := ""


static func make(text_key: String, icon_kind: Icon, is_locked: bool) -> MenuTile:
	var t := MenuTile.new()
	t.glyph = icon_kind
	t.locked = is_locked
	UiKit.used_keys.append(text_key)
	t._caption = Loc.key(text_key)
	t.name = text_key.get_slice(".", 2).capitalize()
	if is_locked:
		UiKit.used_keys.append("title.soon")
		t._soon = Loc.key("title.soon")
		t.disabled = true
	t.focus_mode = Control.FOCUS_NONE
	t.flat = true
	t.custom_minimum_size = Vector2(TILE, TILE + 20.0)
	return t


## Switch a tile between locked and live. A system that lands behind a tile calls this with
## false: the tile then draws without the dim, the lock and the Soon tag, and takes presses.
func set_locked(value: bool) -> void:
	locked = value
	disabled = value
	if value and _soon == "":
		UiKit.used_keys.append("title.soon")
		_soon = Loc.key("title.soon")
	queue_redraw()


func _ready() -> void:
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _draw() -> void:
	var side := minf(size.x, size.y - 20.0)
	var x0 := (size.x - side) * 0.5
	var pressed_dy := 3.0 if button_pressed else 0.0
	var face := Rect2(x0, 0.0 + pressed_dy, side, side - 6.0)
	var lip := Rect2(x0, 6.0, side, side - 6.0)
	var dim := 0.5 if locked else 1.0
	draw_style_box(_box(WOOD_DARK.lerp(Color.BLACK, 0.2), 16), lip)
	draw_style_box(_box(WOOD.lerp(Color(0.3, 0.3, 0.3), 1.0 - dim), 16, WOOD_DARK), face)
	draw_style_box(_box(WOOD_LIGHT.lerp(Color(0.35, 0.35, 0.35), 1.0 - dim), 12), face.grow(-5.0))
	_glyph(face.get_center() + Vector2(0.0, -1.0), side * 0.3, dim)
	if locked:
		_lock(face.end - Vector2(14.0, 14.0))
		var tag := Rect2(x0 + side * 0.5 - 24.0, 3.0, 48.0, 15.0)
		draw_style_box(_box(Color(0.1, 0.07, 0.05, 0.92), 8), tag)
		var f := load(UiTokens.FONT_DISPLAY) as Font
		var ts := f.get_string_size(_soon, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		draw_string(f, Vector2(tag.get_center().x - ts.x * 0.5, tag.position.y + 11.5), _soon, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CREAM)
	var font := load(UiTokens.FONT_DISPLAY) as Font
	var cs := font.get_string_size(_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION)
	var cp := Vector2(size.x * 0.5 - cs.x * 0.5, size.y - 5.0)
	var col := CREAM if not locked else Color(CREAM, 0.6)
	draw_string_outline(font, cp, _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION, 6, WOOD_DARK)
	draw_string(font, cp, _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION, col)


func _box(color: Color, radius: int, edge: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	if edge.a > 0.0:
		b.border_color = edge
		b.set_border_width_all(2)
	return b


func _lock(c: Vector2) -> void:
	draw_circle(c, 11.0, Color(0.1, 0.07, 0.05, 0.92))
	draw_rect(Rect2(c + Vector2(-5.0, -1.0), Vector2(10.0, 8.0)), CREAM)
	draw_arc(c + Vector2(0.0, -2.0), 4.0, PI, TAU, 10, CREAM, 2.0)


func _glyph(c: Vector2, r: float, dim: float) -> void:
	var m := func(col: Color) -> Color: return col.lerp(Color(0.5, 0.5, 0.5), 1.0 - dim)
	match glyph:
		Icon.GIFT:
			draw_rect(Rect2(c + Vector2(-r, -r * 0.2), Vector2(r * 2.0, r * 1.2)), m.call(RED))
			draw_rect(Rect2(c + Vector2(-r * 1.1, -r * 0.7), Vector2(r * 2.2, r * 0.6)), m.call(Color(0.95, 0.3, 0.25)))
			draw_rect(Rect2(c + Vector2(-r * 0.15, -r * 0.7), Vector2(r * 0.3, r * 1.7)), m.call(GOLD))
		Icon.CALENDAR:
			draw_rect(Rect2(c + Vector2(-r, -r), Vector2(r * 2.0, r * 2.0)), m.call(CREAM))
			draw_rect(Rect2(c + Vector2(-r, -r), Vector2(r * 2.0, r * 0.55)), m.call(RED))
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.5, r * 0.2), c + Vector2(-r * 0.1, r * 0.6), c + Vector2(r * 0.6, -r * 0.1)]), m.call(GREEN), 4.0)
		Icon.TROPHY:
			draw_circle(c + Vector2(0.0, -r * 0.2), r * 0.85, m.call(GOLD))
			draw_rect(Rect2(c + Vector2(-r * 0.15, r * 0.4), Vector2(r * 0.3, r * 0.5)), m.call(GOLD))
			draw_rect(Rect2(c + Vector2(-r * 0.6, r * 0.8), Vector2(r * 1.2, r * 0.3)), m.call(Color(0.7, 0.45, 0.1)))
		Icon.SHOP:
			draw_rect(Rect2(c + Vector2(-r, -r * 0.1), Vector2(r * 2.0, r * 1.1)), m.call(CREAM))
			for i in 4:
				var col: Color = RED if i % 2 == 0 else CREAM
				draw_rect(Rect2(c + Vector2(-r + i * r * 0.5, -r * 0.9), Vector2(r * 0.5, r * 0.8)), m.call(col))
		Icon.CARDS:
			draw_rect(Rect2(c + Vector2(-r * 0.9, -r * 0.8), Vector2(r * 1.3, r * 1.7)), m.call(Color(0.2, 0.3, 0.6)))
			draw_rect(Rect2(c + Vector2(-r * 0.4, -r * 0.95), Vector2(r * 1.3, r * 1.7)), m.call(CREAM))
			draw_circle(c + Vector2(r * 0.25, -r * 0.1), r * 0.3, m.call(BLUE))
		Icon.UPGRADE:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(r * 0.4, 0.0), c + Vector2(r * 0.4, r), c + Vector2(-r * 0.4, r), c + Vector2(-r * 0.4, 0.0), c + Vector2(-r, 0.0)]), m.call(GREEN))
		Icon.BESTIARY:
			# a skull: cranium, jaw, two dark eyes
			draw_circle(c + Vector2(0.0, -r * 0.2), r * 0.8, m.call(CREAM))
			draw_rect(Rect2(c + Vector2(-r * 0.45, r * 0.4), Vector2(r * 0.9, r * 0.6)), m.call(CREAM))
			draw_circle(c + Vector2(-r * 0.32, -r * 0.2), r * 0.2, m.call(WOOD_DARK))
			draw_circle(c + Vector2(r * 0.32, -r * 0.2), r * 0.2, m.call(WOOD_DARK))
		Icon.HEROES:
			draw_circle(c + Vector2(0.0, -r * 0.45), r * 0.5, m.call(CREAM))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, r), c + Vector2(-r * 0.6, r * 0.2), c + Vector2(r * 0.6, r * 0.2), c + Vector2(r * 0.8, r)]), m.call(BLUE))
