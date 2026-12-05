class_name HeroCrest
extends Control
## The badge in the lobby's top left corner: a shield, the name of the hero who will walk into
## the next run, and that hero's level. It reads the hero from the data the run will use, so
## it is a fact about the game, not a profile: there is no player level to show yet.

const PLATE := Color(0.10, 0.08, 0.06, 0.82)
const GOLD := Color(1.0, 0.78, 0.22)
const BLUE := Color(0.22, 0.38, 0.75)
const CREAM := Color(1.0, 0.95, 0.82)
const DIM := Color(0.8, 0.76, 0.66)

var _name := ""
var _level := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh()


## Read the hero again (after the player picks another).
func refresh() -> void:
	var game := get_node_or_null("/root/Game")
	var data := get_node_or_null("/root/Data")
	var level := 1
	var hero: HeroDef = null
	if data != null and data.registry != null:
		var want: StringName = game.next_hero if game != null else &""
		if want != &"" and data.heroes.has(want):
			hero = data.heroes[want]
		else:
			for id in data.ids("heroes"):
				var def := data.heroes.get(id) as HeroDef
				if def != null and (hero == null or def.unlock_tier < hero.unlock_tier):
					hero = def
		if game != null:
			level = maxi(1, game.next_hero_level)
	UiKit.used_keys.append("title.hero.level")
	_name = Loc.key(hero.name_key) if hero != null else ""
	_level = Loc.key("title.hero.level", {"n": level})
	queue_redraw()


func _draw() -> void:
	var h := size.y
	var plate := Rect2(h * 0.55, 6.0, size.x - h * 0.55, h - 12.0)
	var box := StyleBoxFlat.new()
	box.bg_color = PLATE
	box.set_corner_radius_all(int(plate.size.y * 0.5))
	box.corner_radius_top_left = 8
	box.corner_radius_bottom_left = 8
	draw_style_box(box, plate)
	var c := Vector2(h * 0.5, h * 0.5)
	var s := h * 0.46
	var shield := PackedVector2Array([c + Vector2(-s, -s), c + Vector2(s, -s), c + Vector2(s, s * 0.2), c + Vector2(0.0, s * 1.05), c + Vector2(-s, s * 0.2)])
	var rim := PackedVector2Array()
	for p in shield:
		rim.append(c + (p - c) * 1.12)
	draw_colored_polygon(rim, GOLD)
	draw_colored_polygon(shield, BLUE)
	# a crown on the shield
	var k := s * 0.5
	draw_colored_polygon(PackedVector2Array([c + Vector2(-k, k * 0.6), c + Vector2(-k, -k * 0.4), c + Vector2(-k * 0.45, k * 0.1), c + Vector2(0.0, -k * 0.7), c + Vector2(k * 0.45, k * 0.1), c + Vector2(k, -k * 0.4), c + Vector2(k, k * 0.6)]), GOLD)
	var font := ThemeDB.fallback_font
	var tx := h + 6.0
	draw_string_outline(font, Vector2(tx, h * 0.46), _name, HORIZONTAL_ALIGNMENT_LEFT, size.x - tx - 8.0, 20, 5, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(tx, h * 0.46), _name, HORIZONTAL_ALIGNMENT_LEFT, size.x - tx - 8.0, 20, CREAM)
	draw_string(font, Vector2(tx, h * 0.8), _level, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, DIM)
