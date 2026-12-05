extends SceneTree
## Builds `ui/coinkeep_theme.tres` from `ui/ui_tokens.gd`.
##
##   godot --headless --script tools/build_theme.gd
##
## The theme is build output, the way `assets/baked/` is: change a token, re-run this, and the
## theme follows. Nothing in the .tres is hand-tuned, so a colour cannot drift from the token
## table. `tests/` should re-run it and diff, so a hand edit to the .tres fails CI.

const OUT := "res://ui/coinkeep_theme.tres"

var _theme := Theme.new()
var _f_display: Font
var _f_ui: Font
var _f_ui_medium: Font
var _f_ui_semi: Font
var _f_ui_bold: Font
var _f_num: Font
var _f_num_big: Font


func _initialize() -> void:
	_load_fonts()
	_base()
	_buttons()
	_labels()
	_panels()
	_bars()
	_misc()
	var err := ResourceSaver.save(_theme, OUT)
	print("build_theme: ", OUT, " -> ", error_string(err), " (", _theme.get_type_variation_list("Button").size(), " button variations)")
	quit(0 if err == OK else 1)


func _load_fonts() -> void:
	_f_display = load(UiTokens.FONT_DISPLAY)
	_f_ui = load(UiTokens.FONT_UI)
	_f_ui_medium = load(UiTokens.FONT_UI_MEDIUM)
	_f_ui_semi = load(UiTokens.FONT_UI_SEMIBOLD)
	_f_ui_bold = load(UiTokens.FONT_UI_BOLD)
	_f_num = _tabular(_f_ui_bold)
	_f_num_big = _tabular(_f_ui_bold)


## Tabular figures, so a coin count that goes 9 -> 10 does not shift the label beside it.
func _tabular(base: Font) -> Font:
	var v := FontVariation.new()
	v.base_font = base
	v.opentype_features = {"tnum": 1}
	return v


func _base() -> void:
	_theme.default_font = _f_ui
	_theme.default_font_size = UiTokens.SIZE_BODY
	# every Control gets a readable base; the variations below narrow it
	_theme.set_color("font_color", "Label", UiTokens.CREAM)
	_theme.set_font("font", "Label", _f_ui_medium)
	_theme.set_font_size("font_size", "Label", UiTokens.SIZE_BODY)


func _button(kind: String, text: Color, fill: Color, lip: Color, edge: Color, radius: int = UiTokens.R_BTN) -> void:
	_theme.set_stylebox("normal", kind, UiTokens.button_box(fill, lip, edge, radius))
	_theme.set_stylebox("hover", kind, UiTokens.button_box(fill.lightened(0.06), lip, edge, radius))
	_theme.set_stylebox("pressed", kind, UiTokens.button_box(fill, lip, edge, radius, true))
	_theme.set_stylebox("disabled", kind, UiTokens.button_box(Color(fill.r, fill.g, fill.b, 0.35), lip, edge, radius))
	var focus := UiTokens.button_box(fill, lip, UiTokens.GOLD_400, radius)
	focus.draw_center = false
	_theme.set_stylebox("focus", kind, focus)
	_theme.set_font("font", kind, _f_ui_bold)
	_theme.set_font_size("font_size", kind, UiTokens.SIZE_BODY)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		_theme.set_color(state, kind, text)
	_theme.set_color("font_disabled_color", kind, Color(text.r, text.g, text.b, 0.45))
	_theme.set_constant("h_separation", kind, UiTokens.SPACE_2)


func _buttons() -> void:
	# the base Button is the secondary: slate face, cream word, gold never wasted
	_button("Button", UiTokens.CREAM, UiTokens.INK_700, UiTokens.INK_900, UiTokens.LINE_500)

	_variation("BtnPrimary", "Button")
	_button("BtnPrimary", UiTokens.INK_950, UiTokens.GOLD_500, UiTokens.GOLD_700, UiTokens.GOLD_700, UiTokens.R_CTA)
	_theme.set_font("font", "BtnPrimary", _f_display)
	_theme.set_font_size("font_size", "BtnPrimary", UiTokens.SIZE_HEAD + 2)

	_variation("BtnSecondary", "Button")
	_button("BtnSecondary", UiTokens.CREAM, UiTokens.INK_700, UiTokens.INK_900, UiTokens.LINE_500)

	_variation("BtnGhost", "Button")
	_button("BtnGhost", UiTokens.GOLD_400, Color(0, 0, 0, 0), UiTokens.INK_900, Color(0, 0, 0, 0))
	_theme.set_font("font", "BtnGhost", _f_ui_semi)

	_variation("BtnDanger", "Button")
	_button("BtnDanger", UiTokens.CREAM, UiTokens.DANGER_DEEP, Color("#5E1410"), Color("#5E1410"))

	_variation("BtnLocked", "Button")
	_button("BtnLocked", UiTokens.MUTED, UiTokens.INK_800, UiTokens.INK_900, UiTokens.LINE_800)
	_theme.set_font("font", "BtnLocked", _f_ui_semi)

	# a 44 square in the HUD corner: slate face, gold glyph
	_variation("BtnIcon", "Button")
	_button("BtnIcon", UiTokens.GOLD_400, UiTokens.INK_700, UiTokens.INK_900, UiTokens.LINE_500, UiTokens.R_BTN)
	_theme.set_constant("h_separation", "BtnIcon", 0)

	_variation("BtnIconGold", "Button")
	_button("BtnIconGold", UiTokens.INK_950, UiTokens.GOLD_500, UiTokens.GOLD_700, UiTokens.GOLD_700, UiTokens.R_CHIP)

	# the bottom tab: flat, no lip, the selected one lifts
	_variation("BtnTab", "Button")
	_button("BtnTab", UiTokens.CREAM_DIM, Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), UiTokens.R_CHIP)
	_theme.set_font("font", "BtnTab", _f_ui_semi)
	_theme.set_font_size("font_size", "BtnTab", UiTokens.SIZE_MICRO)

	_variation("BtnTabOn", "Button")
	_button("BtnTabOn", UiTokens.GOLD_400, Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), UiTokens.R_CHIP)
	_theme.set_font("font", "BtnTabOn", _f_ui_semi)
	_theme.set_font_size("font_size", "BtnTabOn", UiTokens.SIZE_MICRO)

	# segmented control: the chosen segment is a gold plate, the others are quiet
	_variation("BtnSegOn", "Button")
	_button("BtnSegOn", UiTokens.INK_950, UiTokens.GOLD_500, UiTokens.GOLD_700, UiTokens.GOLD_700, UiTokens.R_BTN)
	_theme.set_font_size("font_size", "BtnSegOn", UiTokens.SIZE_SMALL)

	_variation("BtnSegOff", "Button")
	_button("BtnSegOff", UiTokens.CREAM_DIM, UiTokens.INK_800, UiTokens.INK_900, UiTokens.LINE_800, UiTokens.R_BTN)
	_theme.set_font_size("font_size", "BtnSegOff", UiTokens.SIZE_SMALL)

	# a lobby tile: 58 square, an icon and a word under it
	_variation("BtnTile", "Button")
	_button("BtnTile", UiTokens.CREAM, UiTokens.INK_800, UiTokens.INK_950, UiTokens.LINE_700, UiTokens.R_TILE)
	_theme.set_font_size("font_size", "BtnTile", UiTokens.SIZE_MICRO)

	_variation("BtnTileLocked", "Button")
	_button("BtnTileLocked", UiTokens.MUTED, UiTokens.INK_800, UiTokens.INK_950, UiTokens.LINE_800, UiTokens.R_TILE)
	_theme.set_font_size("font_size", "BtnTileLocked", UiTokens.SIZE_MICRO)


func _label(name: String, font: Font, size: int, color: Color, outline: int = 0, outline_color: Color = UiTokens.INK_950) -> void:
	_variation(name, "Label")
	_theme.set_font("font", name, font)
	_theme.set_font_size("font_size", name, size)
	_theme.set_color("font_color", name, color)
	if outline > 0:
		_theme.set_color("font_outline_color", name, outline_color)
		_theme.set_constant("outline_size", name, outline)


func _labels() -> void:
	# over the world, so the big ones carry an outline: a title on grass is unreadable without it
	_label("LabelDisplay", _f_display, UiTokens.SIZE_DISPLAY, UiTokens.CREAM, 6)
	_label("LabelHead", _f_display, UiTokens.SIZE_HEAD, UiTokens.CREAM, 4)
	_label("LabelBody", _f_ui_medium, UiTokens.SIZE_BODY, UiTokens.CREAM)
	_label("LabelBodyDim", _f_ui_medium, UiTokens.SIZE_BODY, UiTokens.CREAM_DIM)
	_label("LabelSmall", _f_ui_semi, UiTokens.SIZE_SMALL, UiTokens.CREAM_DIM)
	_label("LabelMicro", _f_ui_bold, UiTokens.SIZE_MICRO, UiTokens.MUTED)
	_label("LabelCaption", _f_ui_semi, UiTokens.SIZE_SMALL, UiTokens.CREAM, UiTokens.OUTLINE)
	_label("LabelNumeral", _f_num, UiTokens.SIZE_NUM, UiTokens.CREAM)
	_label("LabelNumeralBig", _f_num_big, UiTokens.SIZE_NUM_BIG, UiTokens.GOLD_400)
	_label("LabelGold", _f_ui_semi, UiTokens.SIZE_SMALL, UiTokens.GOLD_400)
	_label("LabelDanger", _f_ui_semi, UiTokens.SIZE_SMALL, UiTokens.DANGER_LIGHT)
	_label("LabelSuccess", _f_ui_semi, UiTokens.SIZE_SMALL, UiTokens.SUCCESS)
	_label("LabelOnGold", _f_ui_bold, UiTokens.SIZE_BODY, UiTokens.INK_950)
	_label("LabelSoon", _f_ui_bold, UiTokens.SIZE_MICRO, UiTokens.MUTED)


func _panels() -> void:
	_theme.set_stylebox("panel", "PanelContainer", UiTokens.panel_box())
	_theme.set_stylebox("panel", "Panel", UiTokens.panel_box())

	_variation("PanelCard", "PanelContainer")
	_theme.set_stylebox("panel", "PanelCard", UiTokens.panel_box(UiTokens.INK_800, UiTokens.R_PANEL, UiTokens.LINE_700))

	# the card sheet: a bottom sheet, so the bottom corners are square and it reads as attached
	_variation("PanelSheet", "PanelContainer")
	var sheet := UiTokens.panel_box(UiTokens.INK_900, 0, UiTokens.LINE_700)
	sheet.corner_radius_top_left = 20
	sheet.corner_radius_top_right = 20
	sheet.content_margin_left = UiTokens.SPACE_5
	sheet.content_margin_right = UiTokens.SPACE_5
	_theme.set_stylebox("panel", "PanelSheet", sheet)

	_variation("PanelDialog", "PanelContainer")
	var dialog := UiTokens.panel_box(UiTokens.INK_900, UiTokens.R_PANEL, UiTokens.GOLD_700)
	dialog.shadow_size = 20
	dialog.shadow_offset = Vector2(0.0, 8.0)
	dialog.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	dialog.content_margin_left = UiTokens.SPACE_5
	dialog.content_margin_right = UiTokens.SPACE_5
	dialog.content_margin_top = UiTokens.SPACE_4
	dialog.content_margin_bottom = UiTokens.SPACE_4
	_theme.set_stylebox("panel", "PanelDialog", dialog)

	_variation("PanelHud", "PanelContainer")
	var hud := UiTokens.panel_box(Color(UiTokens.INK_900.r, UiTokens.INK_900.g, UiTokens.INK_900.b, 0.94), UiTokens.R_BTN, UiTokens.LINE_800, false)
	hud.content_margin_left = UiTokens.SPACE_3
	hud.content_margin_right = UiTokens.SPACE_3
	hud.content_margin_top = UiTokens.SPACE_1
	hud.content_margin_bottom = UiTokens.SPACE_1
	_theme.set_stylebox("panel", "PanelHud", hud)

	_variation("PanelToast", "PanelContainer")
	var toast := UiTokens.panel_box(Color(UiTokens.INK_950.r, UiTokens.INK_950.g, UiTokens.INK_950.b, 0.92), UiTokens.R_BTN, UiTokens.LINE_800, false)
	_theme.set_stylebox("panel", "PanelToast", toast)

	# a chip: the coin and gem pills, the wave badge. Pill radius is half the row height.
	_variation("PanelChip", "PanelContainer")
	var chip := UiTokens.panel_box(Color(UiTokens.INK_950.r, UiTokens.INK_950.g, UiTokens.INK_950.b, 0.72), 16, UiTokens.LINE_800, false)
	chip.content_margin_left = UiTokens.SPACE_3
	chip.content_margin_right = UiTokens.SPACE_3
	chip.content_margin_top = UiTokens.SPACE_1
	chip.content_margin_bottom = UiTokens.SPACE_1
	_theme.set_stylebox("panel", "PanelChip", chip)

	_variation("PanelChipGold", "PanelContainer")
	var chip_gold := UiTokens.panel_box(UiTokens.GOLD_500, 16, UiTokens.GOLD_700, false)
	chip_gold.set_border_width_all(UiTokens.STROKE_HAIR)
	chip_gold.content_margin_left = UiTokens.SPACE_3
	chip_gold.content_margin_right = UiTokens.SPACE_3
	chip_gold.content_margin_top = UiTokens.SPACE_1
	chip_gold.content_margin_bottom = UiTokens.SPACE_1
	_theme.set_stylebox("panel", "PanelChipGold", chip_gold)

	# a well: the inside of a bar, a locked slot, a row behind a switch
	_variation("PanelInset", "PanelContainer")
	var inset := UiTokens.panel_box(Color(UiTokens.INK_950.r, UiTokens.INK_950.g, UiTokens.INK_950.b, 0.45), UiTokens.R_CHIP, Color(0, 0, 0, 0), false)
	_inset_margins(inset)
	_theme.set_stylebox("panel", "PanelInset", inset)

	# a deck slot / card row: a well with a rarity edge, set per card
	_variation("PanelSlot", "PanelContainer")
	var slot := UiTokens.panel_box(UiTokens.INK_700, UiTokens.R_CHIP, UiTokens.LINE_700, false)
	_inset_margins(slot)
	_theme.set_stylebox("panel", "PanelSlot", slot)


func _inset_margins(box: StyleBoxFlat) -> void:
	box.content_margin_left = UiTokens.SPACE_2
	box.content_margin_right = UiTokens.SPACE_2
	box.content_margin_top = UiTokens.SPACE_1
	box.content_margin_bottom = UiTokens.SPACE_1


func _bars() -> void:
	_bar("ProgressBar", UiTokens.GOLD_500)
	_bar("BarHp", UiTokens.DANGER)
	_bar("BarGold", UiTokens.GOLD_500)
	_bar("BarTimer", UiTokens.GOLD_400)
	_bar("BarCastle", UiTokens.SUCCESS)


func _bar(name: String, fill: Color) -> void:
	if name != "ProgressBar":
		_variation(name, "ProgressBar")
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	back.set_corner_radius_all(7)
	var front := StyleBoxFlat.new()
	front.bg_color = fill
	front.set_corner_radius_all(7)
	# a lighter top edge, so a flat bar still reads as a filled vessel
	front.border_color = fill.lightened(0.22)
	front.border_width_top = 2
	_theme.set_stylebox("background", name, back)
	_theme.set_stylebox("fill", name, front)
	_theme.set_font_size("font_size", name, UiTokens.SIZE_MICRO)


func _misc() -> void:
	# a text field (the language row in settings is the only one today)
	_variation("FieldInput", "LineEdit")
	var normal := UiTokens.panel_box(UiTokens.INK_950, UiTokens.R_CHIP, UiTokens.LINE_700, false)
	_inset_margins(normal)
	var focus := UiTokens.panel_box(UiTokens.INK_950, UiTokens.R_CHIP, UiTokens.GOLD_500, false)
	_inset_margins(focus)
	_theme.set_stylebox("normal", "FieldInput", normal)
	_theme.set_stylebox("focus", "FieldInput", focus)
	_theme.set_color("font_color", "FieldInput", UiTokens.CREAM)
	_theme.set_font("font", "FieldInput", _f_ui_medium)
	_theme.set_font_size("font_size", "FieldInput", UiTokens.SIZE_BODY)

	_theme.set_stylebox("panel", "TooltipPanel", UiTokens.panel_box(UiTokens.INK_950, UiTokens.R_CHIP, UiTokens.LINE_700, false))
	_theme.set_color("font_color", "TooltipLabel", UiTokens.CREAM)
	_theme.set_font("font", "TooltipLabel", _f_ui_semi)
	_theme.set_font_size("font_size", "TooltipLabel", UiTokens.SIZE_SMALL)

	_theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	_theme.set_constant("separation", "HBoxContainer", UiTokens.SPACE_2)
	_theme.set_constant("separation", "VBoxContainer", UiTokens.SPACE_2)
	_theme.set_constant("separation", "GridContainer", UiTokens.SPACE_2)
	_theme.set_constant("h_separation", "GridContainer", UiTokens.SPACE_2)
	_theme.set_constant("v_separation", "GridContainer", UiTokens.SPACE_2)
	_theme.set_constant("separation", "HSeparator", UiTokens.SPACE_2)
	_theme.set_stylebox("separator", "HSeparator", _rule())
	_theme.set_stylebox("separator", "VSeparator", _rule())


func _rule() -> StyleBoxLine:
	var line := StyleBoxLine.new()
	line.color = UiTokens.LINE_800
	line.thickness = 2
	return line


func _variation(variation: String, base: String) -> void:
	_theme.set_type_variation(variation, base)
