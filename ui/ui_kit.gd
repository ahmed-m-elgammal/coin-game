class_name UiKit
extends RefCounted
## The look of every screen: one palette, two boxes, and the builders the screens share.
##
## Every player-visible string is built here through `Loc.key`, and every key that goes
## through a builder is recorded in `used_keys`, so a test can prove that each one exists in
## `data/i18n/strings.csv` (agents.md 5). No screen writes text of its own.
##
## The numbers in this file are drawing: paddings, corner radii, font sizes and the smallest
## tap target. None of them is a number a player feels in the game rules, which live in
## `data/balance.tres` (agents.md 1.3).
##
## The textures under `assets/icons/ui/` are the placeholder set from `PLACEHOLDERS.md`: flat
## colour chips with the asset id printed on them. They are used at icon size, where the print
## is unreadable and the chip is a colour, and every one of them is replaced by the real icon
## at the art drop without a call site moving.

## Panels: near black, so the board stays the bright thing on screen.
const INK := Color(0.063, 0.082, 0.122, 0.94)
const INK_SOFT := Color(0.106, 0.141, 0.196, 0.90)
## Text: warm off white, and a dimmer tone for the second line of anything.
const PAPER := Color("#FFF6E2")
const DIM := Color("#9AA6B8")
## The two accents: coins and danger.
const GOLD := Color("#FFC94A")
const BLOOD := Color("#D8433A")
const LEAF := Color("#57B14A")
const EDGE := Color(0.788, 0.486, 0.063, 0.55)

const SIZE_TITLE := 42
const SIZE_HEAD := 24
const SIZE_BODY := 19
const SIZE_SMALL := 15

## The smallest thing a thumb may be asked to hit, in pixels (port plan 3.2).
const TOUCH := 56.0
const GAP := 10

## The direction, in four colours: the two button faces, what sits on each, and the accent a
## switch or a number uses. A screen asks for `primary` and gets the direction's action colour,
## so no screen has to know what that colour is.
const PRIMARY := Color("#F5A623")
const SECONDARY := Color(0.133, 0.173, 0.239, 0.92)
const ON_PRIMARY := Color("#10151F")
const ON_SECONDARY := Color("#FFF6E2")
const ACCENT := Color("#FFC94A")
## Every panel's hairline and corner, so the whole UI changes thickness together.
const BORDER := 2
const R_KIT := 16
const R_BTN_KIT := 12

## Card rarity, indexed by CardDef.Rarity: common, rare, epic.
const RARITY_COLORS := [Color("#8C9AAD"), Color("#4A86E8"), Color("#9B5DE5")]

const ICON_COIN := "res://assets/icons/ui/icon_coin.png"
const ICON_WAVE := "res://assets/icons/ui/icon_wave.png"
const ICON_CASTLE := "res://assets/icons/ui/icon_castle_hp.png"
const ICON_MUSIC_ON := "res://assets/icons/ui/icon_music_on.png"
const ICON_MUSIC_OFF := "res://assets/icons/ui/icon_music_off.png"
const ICON_SOUND_ON := "res://assets/icons/ui/icon_sound_on.png"
const ICON_SOUND_OFF := "res://assets/icons/ui/icon_sound_off.png"
const ICON_REROLL := "res://assets/icons/ui/icon_reroll.png"
const ICON_THREAT := "res://assets/icons/ui/threat_badge.png"
const ICON_GEM := "res://assets/icons/ui/rarity_gem_common.png"
const ICON_PAUSE := "res://assets/icons/ui/icon_pause.png"

## Every translation key a builder has been asked for, in the order they were used. The test
## walks this and fails on a key the CSV does not have.
static var used_keys: Array[String] = []


static func reset_keys() -> void:
	used_keys.clear()


static func rarity_color(rarity: int) -> Color:
	return RARITY_COLORS[clampi(rarity, 0, RARITY_COLORS.size() - 1)]


# --- boxes ------------------------------------------------------------------------------

static func panel_style(fill: Color = INK, edge: Color = EDGE, radius: int = R_KIT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(BORDER)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 16.0
	box.content_margin_right = 16.0
	box.content_margin_top = 12.0
	box.content_margin_bottom = 12.0
	return box


static func button_style(fill: Color, radius: int = R_BTN_KIT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 10.0
	return box


static func panel(fill: Color = INK, radius: int = 16) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", panel_style(fill, EDGE, radius))
	return node


# --- text -------------------------------------------------------------------------------

static func label(text: String, size: int = SIZE_BODY, color: Color = PAPER) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## A label whose text is a translation key. This is the only place a screen gets words.
## Text that sits on the board, not on a panel: a dark outline keeps it readable on grass and
## sand alike.
const OUTLINE := Color(0.03, 0.05, 0.04, 0.92)
const OUTLINE_PX := 5

static func outlined(node: Label, colour: Color = OUTLINE, px: int = OUTLINE_PX) -> Label:
	node.add_theme_color_override("font_outline_color", colour)
	node.add_theme_constant_override("outline_size", px)
	return node

static func key_label(text_key: String, size: int = SIZE_BODY, color: Color = PAPER, params: Dictionary = {}) -> Label:
	if not used_keys.has(text_key):
		used_keys.append(text_key)
	return label(Loc.key(text_key, params), size, color)


# --- controls ---------------------------------------------------------------------------

static func button(text_key: String, primary: bool = true, size: int = SIZE_BODY) -> Button:
	if not used_keys.has(text_key):
		used_keys.append(text_key)
	var node := Button.new()
	node.text = Loc.key(text_key)
	node.add_theme_font_size_override("font_size", size)
	node.custom_minimum_size = Vector2(0.0, TOUCH)
	node.focus_mode = Control.FOCUS_NONE
	# an icon must never grow the button: the placeholder art is 256 px a side, and a button
	# that sizes to its icon is a button the size of the screen
	node.expand_icon = true
	var base := PRIMARY if primary else SECONDARY
	node.add_theme_stylebox_override("normal", button_style(base))
	node.add_theme_stylebox_override("hover", button_style(base.lightened(0.08)))
	node.add_theme_stylebox_override("pressed", button_style(base.darkened(0.18)))
	node.add_theme_stylebox_override("disabled", button_style(Color(base.r, base.g, base.b, 0.35)))
	node.add_theme_stylebox_override("focus", button_style(base))
	node.add_theme_color_override("font_color", ON_PRIMARY if primary else ON_SECONDARY)
	node.add_theme_color_override("font_hover_color", ON_PRIMARY if primary else ON_SECONDARY)
	node.add_theme_color_override("font_pressed_color", ON_PRIMARY if primary else ON_SECONDARY)
	node.add_theme_color_override("font_disabled_color", Color(0.6, 0.6, 0.6, 0.8))
	return node


static func icon(path: String, px: int = 28) -> TextureRect:
	var node := TextureRect.new()
	node.texture = load(path) as Texture2D
	node.custom_minimum_size = Vector2(px, px)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## The dark a surface sits on when it has no panel: black at the top, gone by `height`. A panel
## has an edge, and an edge is what makes a row of numbers read as a toolbar, so the top bar
## takes its contrast from this instead of from a fill behind the numbers.
static func scrim(height: float, top_alpha: float = 0.43) -> TextureRect:
	var node := TextureRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.0, 0.0, top_alpha))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 4
	tex.height = 64
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	node.texture = tex
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.custom_minimum_size = Vector2(0.0, height)
	return node


## A stat: a mark and its number on one line, and the bar under them when there is one. This is
## the one place a number on the field is built, so every stat reads at the same weight and no
## screen grows its own icon beside a number. `align_end` right-aligns the pair over the bar,
## which is how the castle reads in the top right corner.
static func stat(mark_path: String, value: Label, bar: Control = null, mark_px: int = 26,
		gap: int = 6, align_end: bool = false) -> Control:
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var line := hbox(gap)
	line.name = "StatLine"
	line.alignment = BoxContainer.ALIGNMENT_END if align_end else BoxContainer.ALIGNMENT_BEGIN
	if mark_path != "":
		line.add_child(icon(mark_path, mark_px))
	line.add_child(value)
	if bar == null:
		return line
	var column := vbox(2)
	column.name = "Stat"
	column.add_child(line)
	column.add_child(bar)
	return column


## A stand-in for a stat icon. The icon set is placeholder chips until the art lands
## (ASSETS.md), and three identical chips in one bar say nothing about which stat is which,
## so the HUD's three marks are colour: gold coins, paper wave, blood castle.
static func chip(color: Color, px: int = 22) -> Control:
	var node := Panel.new()
	node.custom_minimum_size = Vector2(px, px)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# a bar taller than the mark must not stretch it into a pill
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(px * 0.5))
	node.add_theme_stylebox_override("panel", style)
	return node


## A square switch: music, sound. The mark is a colour block rather than an icon, because two
## identical placeholder chips cannot say which switch is which and an icon swap between two
## identical images cannot show the state. `set_switch` paints it.
static func switch_button(px: int = 44) -> Button:
	var node := Button.new()
	node.custom_minimum_size = Vector2(px, px)
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_stylebox_override("normal", button_style(INK_SOFT, 10))
	node.add_theme_stylebox_override("hover", button_style(INK_SOFT.lightened(0.10), 10))
	node.add_theme_stylebox_override("pressed", button_style(INK_SOFT.darkened(0.20), 10))
	node.add_theme_stylebox_override("focus", button_style(INK_SOFT, 10))
	var mark := Panel.new()
	mark.name = "Mark"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# square in the middle of the button, whatever the button is stretched to
	var side: float = px * 0.4
	mark.set_anchors_preset(Control.PRESET_CENTER)
	mark.offset_left = -side * 0.5
	mark.offset_top = -side * 0.5
	mark.offset_right = side * 0.5
	mark.offset_bottom = side * 0.5
	var style := StyleBoxFlat.new()
	style.bg_color = DIM
	style.set_corner_radius_all(int(px * 0.2))
	mark.add_theme_stylebox_override("panel", style)
	node.add_child(mark)
	return node


## Paint a switch's mark: its colour when it is on, a dim grey when it is off.
static func set_switch(node: Button, on: bool, color: Color) -> void:
	# a labelled switch says On or Off in words, so state never rests on colour alone
	if node.has_meta("labelled"):
		for key in ["settings.on", "settings.off"]:
			if not used_keys.has(key):
				used_keys.append(key)
		node.text = Loc.key("settings.on" if on else "settings.off")
		node.add_theme_font_size_override("font_size", SIZE_SMALL)
		node.add_theme_color_override("font_color", color if on else DIM)
		node.add_theme_color_override("font_hover_color", color if on else DIM)
		node.add_theme_color_override("font_pressed_color", color if on else DIM)
		return
	var mark := node.get_node_or_null("Mark") as Panel
	if mark == null:
		return
	# the icon switches in the HUD: off is also a smaller mark, not only a paler one
	var side: float = node.custom_minimum_size.x * (0.4 if on else 0.22)
	mark.offset_left = -side * 0.5
	mark.offset_top = -side * 0.5
	mark.offset_right = side * 0.5
	mark.offset_bottom = side * 0.5
	var style := mark.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return
	style.bg_color = color if on else Color(color.r, color.g, color.b, 0.22)


## A square icon button: the HUD's two switches, and the chest.
static func icon_button(path: String, px: int = 44) -> Button:
	var node := Button.new()
	node.icon = load(path) as Texture2D
	node.custom_minimum_size = Vector2(px, px)
	node.expand_icon = true
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_stylebox_override("normal", button_style(INK_SOFT, 10))
	node.add_theme_stylebox_override("hover", button_style(INK_SOFT.lightened(0.10), 10))
	node.add_theme_stylebox_override("pressed", button_style(INK_SOFT.darkened(0.20), 10))
	node.add_theme_stylebox_override("focus", button_style(INK_SOFT, 10))
	return node


static func bar(fill: Color, height: int = 14) -> ProgressBar:
	var node := ProgressBar.new()
	node.show_percentage = false
	node.custom_minimum_size = Vector2(0.0, height)
	node.max_value = 1.0
	node.value = 1.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	back.set_corner_radius_all(7)
	node.add_theme_stylebox_override("background", back)
	var front := StyleBoxFlat.new()
	front.bg_color = fill
	front.set_corner_radius_all(7)
	node.add_theme_stylebox_override("fill", front)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func hbox(separation: int = GAP) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func vbox(separation: int = GAP) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## A full rect, transparent Control: the backdrop a screen lays its panel on, and the thing
## that swallows taps meant for the board while the screen is up.
static func full_rect(parent: Control, node: Control, block_taps: bool = true) -> Control:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter = Control.MOUSE_FILTER_STOP if block_taps else Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node
