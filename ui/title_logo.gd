class_name TitleLogo
extends Control
## The game's name drawn as art: gold block letters with a dark outline and a stepped
## extrusion, a coin stack, and a red banner carrying the tagline. It is drawn, not set as a
## label, so it can bob, glint and scale with the screen. Words come from the string table.
##
## The numbers here are drawing: sizes, offsets, colours and the speed of the glint.

const GOLD_TOP := Color("#FFE08A")
const GOLD_MID := Color("#FFC94A")
const GOLD_DEEP := Color("#C97C10")
const EDGE := Color("#0A0E16")
const RIBBON := Color("#D8433A")
const RIBBON_DARK := Color("#9E2620")
const RIBBON_LIGHT := Color("#F0705F")
const CREAM := Color("#FFF6E2")

const NAME_SIZE := 78
const TAG_SIZE := 15
const EXTRUDE := 7
const GLINT_PERIOD := 3.4

var _name_text := ""
var _tag_text := ""
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(ART_W * 0.5, ART_H * 0.5)
	_name_text = Loc.key("title.game.name")
	_tag_text = Loc.key("title.tagline")
	UiKit.used_keys.append("title.game.name")
	UiKit.used_keys.append("title.tagline")


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


## The art is drawn in a 340 x 150 box and scaled to whatever box the layout gives it, so it
## fills a phone's width and a tablet's header alike.
const ART_W := 340.0
const ART_H := 150.0


func _draw() -> void:
	var k := minf(size.x / ART_W, size.y / ART_H)
	var origin := Vector2((size.x - ART_W * k) * 0.5, (size.y - ART_H * k) * 0.5)
	draw_set_transform(origin, 0.0, Vector2(k, k))
	_draw_art()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_art() -> void:
	var font := load(UiTokens.FONT_DISPLAY) as Font
	var w := ART_W
	var bob := sin(_t * 1.6) * 3.0
	# the name is scaled to the width it is given, so a narrow phone never clips it
	var fs := NAME_SIZE
	var tw := font.get_string_size(_name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var coin_room := 0.0
	var avail := w - coin_room - 24.0
	if tw > avail:
		fs = int(float(fs) * avail / tw)
		tw = font.get_string_size(_name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var total := tw + coin_room
	var x0 := (w - total) * 0.5 + coin_room
	var base_y := 78.0 + bob


	var pos := Vector2(x0, base_y)
	# the stepped extrusion: the same word, darker, pushed down
	for i in range(EXTRUDE, 0, -1):
		var c := GOLD_DEEP.lerp(EDGE, float(i) / EXTRUDE)
		draw_string(font, pos + Vector2(0.0, i), _name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	draw_string_outline(font, pos + Vector2(0.0, EXTRUDE * 0.5), _name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 16, EDGE)
	draw_string_outline(font, pos, _name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 9, EDGE)
	draw_string(font, pos, _name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD_MID)
	# a bevel: the word again in light gold, one pixel up, so the top edges catch the light
	draw_string(font, pos + Vector2(0.0, -2.0), _name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(GOLD_TOP, 0.6))
	draw_string(font, pos + Vector2(0.0, 1.0), _name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD_MID)
	var ascent := font.get_ascent(fs)
	_glint(Rect2(Vector2(x0, pos.y - ascent), Vector2(tw, ascent * 1.05)))

	_ribbon(Vector2(w * 0.5, base_y + 44.0), minf(w - 16.0, 340.0))


func _glint(area: Rect2) -> void:
	var p := fmod(_t, GLINT_PERIOD) / GLINT_PERIOD
	if p > 0.4:
		return
	var k := p / 0.4
	var x := area.position.x + area.size.x * (k * 1.4 - 0.2)
	var h := area.size.y
	var pts := PackedVector2Array([
		Vector2(x, area.position.y), Vector2(x + 14.0, area.position.y),
		Vector2(x - 6.0, area.position.y + h), Vector2(x - 20.0, area.position.y + h),
	])
	draw_colored_polygon(pts, Color(1.0, 1.0, 0.9, 0.35 * sin(k * PI)))


func _coin_stack(at: Vector2) -> void:
	for i in 4:
		var y := at.y - i * 9.0
		draw_ellipse_coin(Vector2(at.x + (i % 2) * 3.0, y), 24.0, 9.0)
	# a coin on its edge leaning on the stack, with a crown-ish mark
	var c := Vector2(at.x + 28.0, at.y + 4.0)
	draw_circle(c, 17.0, EDGE)
	draw_circle(c, 14.5, GOLD_MID)
	draw_circle(c, 10.0, GOLD_TOP)
	draw_circle(c, 7.0, GOLD_MID)


func draw_ellipse_coin(c: Vector2, rx: float, ry: float) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	var side := PackedVector2Array()
	for p in pts:
		side.append(p + Vector2(0.0, 5.0))
	draw_colored_polygon(side, GOLD_DEEP)
	draw_colored_polygon(pts, GOLD_MID)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.72)
	draw_colored_polygon(inner, GOLD_TOP)


func _ribbon(center: Vector2, width: float) -> void:
	var h := 34.0
	var half := width * 0.5
	var y := center.y
	# the tails
	for s in [-1.0, 1.0]:
		var xo: float = center.x + s * (half - 6.0)
		var tail := PackedVector2Array([
			Vector2(xo, y - h * 0.3), Vector2(xo + s * 26.0, y - h * 0.3),
			Vector2(xo + s * 14.0, y + h * 0.1), Vector2(xo + s * 26.0, y + h * 0.5),
			Vector2(xo, y + h * 0.5),
		])
		draw_colored_polygon(tail, RIBBON_DARK)
	var body := Rect2(center.x - half + 8.0, y - h * 0.5, width - 16.0, h)
	draw_rect(Rect2(body.position + Vector2(0.0, 4.0), body.size), RIBBON_DARK)
	draw_rect(body, RIBBON)
	draw_rect(Rect2(body.position, Vector2(body.size.x, 4.0)), RIBBON_LIGHT)
	var font := load(UiTokens.FONT_DISPLAY) as Font
	var ts := font.get_string_size(_tag_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE)
	var tp := Vector2(center.x - ts.x * 0.5, y + TAG_SIZE * 0.36)
	draw_string_outline(font, tp, _tag_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, 5, RIBBON_DARK)
	draw_string(font, tp, _tag_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, CREAM)
