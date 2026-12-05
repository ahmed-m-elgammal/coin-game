extends SceneTree
## Renders the Coinkeep sheets from the real theme, so what a sheet shows is what the game
## will draw: every button, panel, chip and bar here is a stock Control carrying a
## `theme_type_variation` from `ui/coinkeep_theme.tres`.
##
##   xvfb-run -a -s "-screen 0 1600x1000x24" godot --rendering-driver opengl3 \
##       --script tools/sheet.gd -- --out /tmp/sheets --mode components
##
## Modes: components, identity. The sheet renders into a 1600x1000 SubViewport, so the output
## size does not depend on the window the renderer happened to get.

const T := preload("res://ui/ui_tokens.gd")
const THEME := preload("res://ui/coinkeep_theme.tres")
const SHEET := Vector2i(1600, 1000)

var _out := "/tmp/sheets"
var _mode := "components"
var _root: Control
var _view: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--out":
				_out = args[i + 1]
				i += 1
			"--mode":
				_mode = args[i + 1]
				i += 1
		i += 1
	DirAccess.make_dir_recursive_absolute(_out)

	_view = SubViewport.new()
	_view.size = SHEET
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.transparent_bg = false
	get_root().add_child(_view)

	_root = Control.new()
	_root.size = Vector2(SHEET)
	_root.theme = THEME
	_view.add_child(_root)
	_bg()
	if _mode == "identity":
		_identity()
	else:
		_components()
	for f in 4:
		await process_frame
	var path := "%s/coinkeep-%s.png" % [_out, _mode]
	var img := _view.get_texture().get_image()
	var err := img.save_png(path)
	print("sheet: ", path, " ", img.get_width(), "x", img.get_height(), " ", error_string(err))
	quit(0 if err == OK else 1)


# --- primitives -------------------------------------------------------------------------

func _bg() -> void:
	var bg := ColorRect.new()
	bg.color = T.INK_950
	bg.size = Vector2(SHEET)
	_root.add_child(bg)
	var band := ColorRect.new()
	band.color = T.INK_900
	band.size = Vector2(SHEET.x, 104)
	_root.add_child(band)
	var rule := ColorRect.new()
	rule.color = T.LINE_800
	rule.position = Vector2(0, 104)
	rule.size = Vector2(SHEET.x, 2)
	_root.add_child(rule)


func _label(text: String, pos: Vector2, variation: String = "LabelBody", w: float = 0.0) -> Label:
	var n := Label.new()
	n.text = text
	n.theme_type_variation = variation
	n.position = pos
	if w > 0.0:
		n.size = Vector2(w, 0)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(n)
	return n


func _button(text: String, pos: Vector2, sz: Vector2, variation: String = "BtnSecondary") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(b)
	return b


func _panel(pos: Vector2, sz: Vector2, variation: String = "PanelCard") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p)
	return p


## A panel that is not added to the sheet: for one placed inside a container.
func _box(sz: Vector2, variation: String = "PanelCard") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _section(title: String, sub: String, pos: Vector2, w: float = 0.0) -> void:
	_label(title, pos, "LabelMicro")
	if sub != "":
		_label(sub, pos + Vector2(0, 18), "LabelSmall", w)


func _swatch(pos: Vector2, color: Color, name: String, hex: String, w: float = 104.0, h: float = 56.0) -> void:
	var p := Panel.new()
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(10)
	st.border_color = Color(1, 1, 1, 0.10)
	st.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", st)
	p.position = pos
	p.size = Vector2(w, h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p)
	_label(name, pos + Vector2(0, h + 4), "LabelSmall")
	_label(hex, pos + Vector2(0, h + 22), "LabelMicro")


# --- icons ------------------------------------------------------------------------------

class Glyph extends Control:
	var kind := "coin"
	var color := T.GOLD_400
	var px := 28.0

	func _draw() -> void:
		var c := size * 0.5
		var r := px * 0.5
		var w := 2.0
		match kind:
			"coin":
				draw_circle(c, r * 0.86, color)
				draw_circle(c, r * 0.54, color.darkened(0.32))
			"wave":
				var pts := PackedVector2Array()
				for i in 13:
					var x := c.x - r + (2.0 * r) * float(i) / 12.0
					pts.append(Vector2(x, c.y + sin(float(i) / 12.0 * TAU) * r * 0.34))
				draw_polyline(pts, color, w)
			"castle":
				var h := r * 0.92
				draw_rect(Rect2(c.x - h * 0.85, c.y - h * 0.15, h * 1.7, h * 0.95), color, false, w)
				for k in 3:
					var x := c.x - h * 0.85 + k * h * 0.62
					draw_rect(Rect2(x, c.y - h * 0.55, h * 0.36, h * 0.42), color, false, w)
			"gear":
				for i in 8:
					var a := TAU * float(i) / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * r * 0.58, c + Vector2(cos(a), sin(a)) * r * 0.95, color, w + 1.0)
				draw_circle(c, r * 0.5, color, false, w)
			"lock":
				draw_rect(Rect2(c.x - r * 0.62, c.y - r * 0.05, r * 1.24, r * 0.85), color, false, w)
				draw_arc(Vector2(c.x, c.y - r * 0.05), r * 0.4, PI, TAU, 16, color, w)
			"chevron":
				draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.35, c.y - r * 0.5), Vector2(c.x + r * 0.28, c.y), Vector2(c.x - r * 0.35, c.y + r * 0.5)]), color, w + 0.5)
			"plus":
				draw_line(Vector2(c.x - r * 0.6, c.y), Vector2(c.x + r * 0.6, c.y), color, w + 1.0)
				draw_line(Vector2(c.x, c.y - r * 0.6), Vector2(c.x, c.y + r * 0.6), color, w + 1.0)
			"cards":
				draw_rect(Rect2(c.x - r * 0.66, c.y - r * 0.8, r * 0.9, r * 1.3), color, false, w)
				draw_rect(Rect2(c.x - r * 0.26, c.y - r * 0.55, r * 0.9, r * 1.3), color, false, w)
			"trophy":
				draw_rect(Rect2(c.x - r * 0.5, c.y - r * 0.78, r, r * 0.72), color, false, w)
				draw_line(Vector2(c.x, c.y - r * 0.06), Vector2(c.x, c.y + r * 0.3), color, w)
				draw_line(Vector2(c.x - r * 0.34, c.y + r * 0.42), Vector2(c.x + r * 0.34, c.y + r * 0.42), color, w)
			"play":
				draw_colored_polygon(PackedVector2Array([Vector2(c.x - r * 0.45, c.y - r * 0.65), Vector2(c.x + r * 0.62, c.y), Vector2(c.x - r * 0.45, c.y + r * 0.65)]), color)
			"pause":
				draw_rect(Rect2(c.x - r * 0.5, c.y - r * 0.6, r * 0.3, r * 1.2), color)
				draw_rect(Rect2(c.x + r * 0.2, c.y - r * 0.6, r * 0.3, r * 1.2), color)
			"sound":
				draw_rect(Rect2(c.x - r * 0.7, c.y - r * 0.28, r * 0.42, r * 0.56), color)
				draw_arc(Vector2(c.x - r * 0.2, c.y), r * 0.6, -0.9, 0.9, 12, color, w)
			"music":
				draw_line(Vector2(c.x + r * 0.1, c.y - r * 0.5), Vector2(c.x + r * 0.1, c.y + r * 0.35), color, w)
				draw_line(Vector2(c.x + r * 0.1, c.y - r * 0.5), Vector2(c.x + r * 0.6, c.y - r * 0.6), color, w)
				draw_circle(Vector2(c.x - r * 0.05, c.y + r * 0.42), r * 0.22, color)


func _glyph(kind: String, pos: Vector2, px: float = 28.0, color: Color = T.GOLD_400) -> Glyph:
	var g := Glyph.new()
	g.kind = kind
	g.px = px
	g.color = color
	g.position = pos
	g.size = Vector2(px, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(g)
	return g


# --- components -------------------------------------------------------------------------

func _components() -> void:
	_label("COINKEEP", Vector2(40, 16), "LabelHead")
	_label("COMPONENT SHEET  v1.0", Vector2(232, 26), "LabelMicro")
	_label("Every control below is drawn by ui/coinkeep_theme.tres, built from ui/ui_tokens.gd. Nothing here is a mockup.", Vector2(40, 62), "LabelSmall")
	_label("gold = value and one action  ·  red = damage  ·  green = a good number, never a fill", Vector2(920, 62), "LabelSmall")
	_label("Godot 4.7.2  ·  667x375 design size", Vector2(1352, 26), "LabelMicro")

	# ---------------- buttons
	_section("BUTTONS", "one gold action per screen; everything else is slate", Vector2(40, 126), 320)
	_button("Play", Vector2(40, 172), Vector2(210, 74), "BtnPrimary")
	_button("Title", Vector2(266, 180), Vector2(120, 58), "BtnSecondary")
	_button("Leaderboard", Vector2(398, 180), Vector2(166, 58), "BtnSecondary")
	_button("Retire", Vector2(576, 180), Vector2(120, 58), "BtnDanger")
	_label("primary", Vector2(40, 252), "LabelMicro")
	_label("secondary", Vector2(266, 244), "LabelMicro")
	_label("secondary", Vector2(398, 244), "LabelMicro")
	_label("destructive", Vector2(576, 244), "LabelMicro")

	_button("Locked", Vector2(40, 292), Vector2(150, 56), "BtnLocked")
	_button("", Vector2(206, 292), Vector2(56, 56), "BtnIcon")
	_glyph("gear", Vector2(220, 306), 28)
	_button("", Vector2(274, 292), Vector2(56, 56), "BtnIconGold")
	_glyph("plus", Vector2(288, 306), 28, T.INK_950)
	_button("", Vector2(342, 292), Vector2(56, 56), "BtnIcon")
	_glyph("pause", Vector2(356, 306), 24)
	_button("", Vector2(410, 292), Vector2(56, 56), "BtnIcon")
	_glyph("music", Vector2(424, 306), 24)
	_label("disabled", Vector2(40, 354), "LabelMicro")
	_label("icon 56: gear, add, pause, sound", Vector2(206, 354), "LabelMicro")

	_label("SEGMENTED", Vector2(40, 388), "LabelMicro")
	_button("Normal", Vector2(40, 408), Vector2(96, 44), "BtnSegOff")
	_button("Hard", Vector2(142, 408), Vector2(80, 44), "BtnSegOn")
	_button("Nightmare", Vector2(228, 408), Vector2(112, 44), "BtnSegOff")

	_label("BOTTOM TABS", Vector2(372, 388), "LabelMicro")
	var names := ["Heroes", "Cards", "Home", "Map", "Events"]
	for k in names.size():
		var on: bool = names[k] == "Home"
		_button(names[k], Vector2(372 + k * 68, 408), Vector2(64, 40), "BtnTabOn" if on else "BtnTab")

	# ---------------- chips, bars, switches
	_section("CHIPS AND BARS", "a value with its icon, and a value with its end", Vector2(780, 126), 380)
	_chip(Vector2(780, 172), "coin", "12,450", false)
	_chip(Vector2(952, 172), "gem", "1,320", false)
	_chip(Vector2(780, 220), "coin", "0", true)
	_chip(Vector2(952, 220), "wave", "Wave 3/20", false)
	_label("wallet, empty", Vector2(780, 258), "LabelMicro")
	_label("run state", Vector2(952, 258), "LabelMicro")

	_bar(Vector2(780, 292), 380, "castle", "85/85", T.DANGER)
	_bar(Vector2(780, 330), 380, "coin", "48 / 120", T.GOLD_500)
	_bar(Vector2(780, 368), 380, "wave", "auto pick 11", T.GOLD_400)
	_label("health: castle hp, red because it is damage", Vector2(780, 400), "LabelMicro")
	_label("value toward a cost", Vector2(780, 418), "LabelMicro")
	_label("countdown: the sheet's auto pick", Vector2(780, 436), "LabelMicro")

	_switch(Vector2(780, 462), true, T.SUCCESS)
	_label("on", Vector2(842, 470), "LabelSmall")
	_switch(Vector2(890, 462), false, T.SUCCESS)
	_label("off", Vector2(952, 470), "LabelSmall")
	_soon_tag(Vector2(1000, 466))
	_label("a switch is a state; a Soon tag is a lock", Vector2(1070, 470), "LabelMicro")

	# ---------------- icons
	_section("ICON LANGUAGE", "24 grid, 2 stroke, gold on slate", Vector2(1200, 126), 360)
	_label("the placeholder chips are not icons", Vector2(1200, 162), "LabelMicro")
	var kinds := ["coin", "wave", "castle", "gear", "lock", "chevron", "plus", "cards", "trophy", "play", "pause", "music"]
	for k in kinds.size():
		var x := 1200 + (k % 4) * 82
		var y := 200 + (k / 4) * 82
		var well := _panel(Vector2(x, y), Vector2(64, 64), "PanelInset")
		var g := Glyph.new()
		g.kind = kinds[k]
		g.px = 30
		g.custom_minimum_size = Vector2(30, 30)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		well.add_child(g)

	# ---------------- panels
	_section("PANELS", "one face, one line, one shadow", Vector2(40, 500), 340)
	var dlg := _panel(Vector2(40, 546), Vector2(340, 236), "PanelDialog")
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	dlg.add_child(dv)
	var dh := Label.new()
	dh.text = "The castle fell"
	dh.theme_type_variation = "LabelHead"
	dv.add_child(dh)
	for line in ["Waves cleared  4 of 20", "Coins collected  78", "Cards taken  1"]:
		var l := Label.new()
		l.text = line
		l.theme_type_variation = "LabelBodyDim"
		dv.add_child(l)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	dv.add_child(spacer)
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	dv.add_child(drow)
	var again := Button.new()
	again.text = "Play again"
	again.theme_type_variation = "BtnSecondary"
	again.custom_minimum_size = Vector2(0, 48)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(again)
	var title := Button.new()
	title.text = "Title"
	title.theme_type_variation = "BtnGhost"
	title.custom_minimum_size = Vector2(0, 48)
	drow.add_child(title)

	var sheet := _panel(Vector2(400, 546), Vector2(340, 236), "PanelSheet")
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	sheet.add_child(sv)
	var handle := Panel.new()
	var hs := StyleBoxFlat.new()
	hs.bg_color = T.LINE_500
	hs.set_corner_radius_all(3)
	handle.add_theme_stylebox_override("panel", hs)
	handle.custom_minimum_size = Vector2(64, 6)
	handle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sv.add_child(handle)
	var sh := HBoxContainer.new()
	sv.add_child(sh)
	var st := Label.new()
	st.text = "Choose a card"
	st.theme_type_variation = "LabelHead"
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(st)
	var timer := Label.new()
	timer.text = "Auto pick 11"
	timer.theme_type_variation = "LabelMicro"
	timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sh.add_child(timer)
	var bar := ProgressBar.new()
	bar.theme_type_variation = "BarTimer"
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = 0.72
	bar.custom_minimum_size = Vector2(0, 10)
	sv.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	sv.add_child(row)
	for k in 3:
		row.add_child(_card_row(100, 130, k))
	_label("a sheet is attached: top corners round, bottom square", Vector2(400, 792), "LabelMicro")
	_label("a dialog floats: all corners round, gold edge, deeper shadow", Vector2(40, 792), "LabelMicro")

	# ---------------- tiles and cards
	_section("TILES", "no system: dimmed, lock, Soon. No fake counters", Vector2(780, 500), 380)
	_tile(Vector2(780, 546), "cards", "Cards", false)
	_tile(Vector2(862, 546), "trophy", "Ranking", true)
	_tile(Vector2(944, 546), "coin", "Shop", true)
	_label("live", Vector2(780, 648), "LabelMicro")
	_label("locked", Vector2(862, 648), "LabelMicro")
	_label("locked", Vector2(944, 648), "LabelMicro")

	var toast := _panel(Vector2(780, 664), Vector2(380, 48), "PanelToast")
	var th := HBoxContainer.new()
	toast.add_child(th)
	var ti := Label.new()
	ti.text = "Card added to your deck"
	ti.theme_type_variation = "LabelSmall"
	ti.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ti.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	th.add_child(ti)
	var tk := Label.new()
	tk.text = "OK"
	tk.theme_type_variation = "LabelGold"
	tk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	th.add_child(tk)
	_label("a toast is a confirmation, never a question", Vector2(780, 720), "LabelMicro")

	_section("CARD", "rarity is the frame edge and the gem", Vector2(1200, 500), 360)
	var card := _panel(Vector2(1200, 546), Vector2(360, 158), "PanelCard")
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 8)
	cv.add_child(cr)
	cr.add_child(_rarity_gem(T.EPIC))
	var ct := Label.new()
	ct.text = "Sharp Arrows"
	ct.theme_type_variation = "LabelBody"
	ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cr.add_child(ct)
	var cost := _box(Vector2(52, 30), "PanelChipGold")
	var cl := Label.new()
	cl.text = "40"
	cl.theme_type_variation = "LabelOnGold"
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost.add_child(cl)
	cr.add_child(cost)
	var body := Label.new()
	body.text = "Archer towers deal 20% more damage."
	body.theme_type_variation = "LabelBodyDim"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(body)
	var rar := Label.new()
	rar.text = "EPIC  ·  TOWER"
	rar.theme_type_variation = "LabelMicro"
	cv.add_child(rar)

	var rarity_row := HBoxContainer.new()
	rarity_row.position = Vector2(1200, 724)
	rarity_row.add_theme_constant_override("separation", 12)
	_root.add_child(rarity_row)
	for k in 3:
		rarity_row.add_child(_card_row(104, 136, k))
	_label("common", Vector2(1200, 866), "LabelMicro")
	_label("rare", Vector2(1316, 866), "LabelMicro")
	_label("epic", Vector2(1432, 866), "LabelMicro")

	# ---------------- states
	_section("PRESS STATE", "the lip is the press: 6 units under the face, gone when held", Vector2(40, 826), 700)
	_state_swatch(Vector2(40, 862), "rest", UiTokens_box("rest"))
	_state_swatch(Vector2(150, 862), "held", UiTokens_box("pressed"))
	_state_swatch(Vector2(260, 862), "disabled", UiTokens_box("disabled"))
	_label("a press moves the face down 3 units and removes the lip. No scale bounce on a HUD button.", Vector2(370, 884), "LabelSmall", 400)


func UiTokens_box(state: String) -> StyleBoxFlat:
	var pressed := state == "pressed"
	var box := T.button_box(T.GOLD_500, T.GOLD_700, T.GOLD_700, T.R_BTN, pressed)
	if state == "disabled":
		box.bg_color = Color(T.GOLD_500.r, T.GOLD_500.g, T.GOLD_500.b, 0.35)
	return box


func _state_swatch(pos: Vector2, word: String, box: StyleBoxFlat) -> void:
	var p := PanelContainer.new()
	p.position = pos
	p.size = Vector2(96, 44)
	p.add_theme_stylebox_override("panel", box)
	var l := Label.new()
	l.text = word
	l.theme_type_variation = "LabelOnGold"
	if box.bg_color.a < 0.9:
		l.add_theme_color_override("font_color", T.CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	_root.add_child(p)


func _chip(pos: Vector2, icon: String, text: String, plus: bool) -> void:
	var p := _panel(pos, Vector2(166, 40), "PanelChip")
	p.clip_contents = true
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	var g := Glyph.new()
	g.kind = icon
	g.px = 22
	if icon == "gem":
		g.color = T.EPIC
	elif icon == "wave":
		g.color = T.CREAM
	g.custom_minimum_size = Vector2(22, 22)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(g)
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "LabelNumeral"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	if plus:
		var b := Button.new()
		b.text = "+"
		b.theme_type_variation = "BtnIconGold"
		b.custom_minimum_size = Vector2(28, 28)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_size_override("font_size", 16)
		h.add_child(b)


func _bar(pos: Vector2, w: float, icon: String, text: String, fill: Color) -> void:
	var p := _panel(pos, Vector2(w, 30), "PanelHud")
	p.clip_contents = true
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var g := Glyph.new()
	g.kind = icon
	g.px = 20
	g.color = fill.lightened(0.28)
	g.custom_minimum_size = Vector2(20, 20)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(g)
	var bar := ProgressBar.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	back.set_corner_radius_all(7)
	var front := StyleBoxFlat.new()
	front.bg_color = fill
	front.set_corner_radius_all(7)
	front.border_color = fill.lightened(0.22)
	front.border_width_top = 2
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", front)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = 0.78
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "LabelNumeral"
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(92, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l)


func _switch(pos: Vector2, on: bool, color: Color) -> void:
	var p := _panel(pos, Vector2(52, 30), "PanelInset")
	var track := Control.new()
	track.custom_minimum_size = Vector2(52, 30)
	p.add_child(track)
	var knob := Panel.new()
	var st := StyleBoxFlat.new()
	st.bg_color = color if on else Color(color.r, color.g, color.b, 0.22)
	st.set_corner_radius_all(9)
	knob.add_theme_stylebox_override("panel", st)
	knob.position = Vector2(22 if on else 2, 4)
	knob.size = Vector2(22, 22)
	track.add_child(knob)


func _soon_tag(pos: Vector2) -> void:
	var p := _panel(pos, Vector2(54, 24), "PanelInset")
	var l := Label.new()
	l.text = "SOON"
	l.theme_type_variation = "LabelSoon"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)


func _tile(pos: Vector2, icon: String, word: String, locked: bool) -> void:
	var v := VBoxContainer.new()
	v.position = pos
	v.add_theme_constant_override("separation", 4)
	_root.add_child(v)
	var b := Button.new()
	b.theme_type_variation = "BtnTileLocked" if locked else "BtnTile"
	b.custom_minimum_size = Vector2(72, 72)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(b)
	var g := Glyph.new()
	g.kind = icon
	g.px = 32
	g.color = T.MUTED if locked else T.GOLD_400
	g.position = Vector2(20, 12)
	g.size = Vector2(32, 32)
	b.add_child(g)
	if locked:
		var lock := Glyph.new()
		lock.kind = "lock"
		lock.px = 16
		lock.color = T.CREAM_DIM
		lock.position = Vector2(50, 6)
		lock.size = Vector2(16, 16)
		b.add_child(lock)
		var tag := Panel.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(T.INK_950.r, T.INK_950.g, T.INK_950.b, 0.88)
		st.set_corner_radius_all(6)
		tag.add_theme_stylebox_override("panel", st)
		tag.position = Vector2(9, 46)
		tag.size = Vector2(54, 18)
		b.add_child(tag)
		var tl := Label.new()
		tl.text = "SOON"
		tl.theme_type_variation = "LabelSoon"
		tl.add_theme_font_size_override("font_size", 10)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.size = Vector2(54, 18)
		tag.add_child(tl)
	var cap := Label.new()
	cap.text = word
	cap.theme_type_variation = "LabelCaption"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.custom_minimum_size = Vector2(72, 0)
	v.add_child(cap)


func _rarity_gem(color: Color) -> Control:
	var g := Glyph.new()
	g.kind = "coin"
	g.px = 16
	g.color = color
	g.custom_minimum_size = Vector2(16, 16)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


func _card_row(w: float = 104, h: float = 136, rarity: int = 0) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(w, h)
	var edge := StyleBoxFlat.new()
	edge.bg_color = T.INK_700
	edge.border_color = T.rarity_color(rarity)
	edge.set_border_width_all(2)
	edge.set_corner_radius_all(8)
	edge.content_margin_left = 6
	edge.content_margin_right = 6
	edge.content_margin_top = 6
	edge.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", edge)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var art := Panel.new()
	var ast := StyleBoxFlat.new()
	ast.bg_color = Color(T.INK_950.r, T.INK_950.g, T.INK_950.b, 0.6)
	ast.set_corner_radius_all(6)
	art.add_theme_stylebox_override("panel", ast)
	art.custom_minimum_size = Vector2(0, h - 58)
	v.add_child(art)
	var t := Label.new()
	t.text = "Sharp Arrows"
	t.theme_type_variation = "LabelSmall"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	return p


# --- identity ---------------------------------------------------------------------------

func _identity() -> void:
	_label("COINKEEP", Vector2(40, 16), "LabelHead")
	_label("VISUAL IDENTITY  v1.0", Vector2(232, 26), "LabelMicro")
	_label("navy signage, hammered gold, over a sunlit low-poly courtyard", Vector2(40, 62), "LabelSmall")
	_label("Baloo 2 ExtraBold (display)  +  Inter (UI)  ·  both SIL OFL 1.1", Vector2(1040, 62), "LabelSmall")

	var logo := LogoArt.new()
	logo.position = Vector2(40, 116)
	logo.size = Vector2(520, 196)
	_root.add_child(logo)
	_label("the lockup: display face, gold ramp, 14 unit ink outline, ribbon for the tagline", Vector2(40, 320), "LabelMicro")

	_section("PALETTE", "ink carries the panel, gold carries the value, nothing else is a fill", Vector2(600, 120), 560)
	var inks := [["ink 950", T.INK_950, "#0A0E16"], ["ink 900", T.INK_900, "#10151F"], ["ink 800", T.INK_800, "#18202E"], ["ink 700", T.INK_700, "#222C3D"], ["ink 600", T.INK_600, "#2E3A4E"]]
	for k in inks.size():
		_swatch(Vector2(600 + k * 112, 156), inks[k][1], inks[k][0], inks[k][2], 104, 56)
	var lines := [["line 800", T.LINE_800, "#26303F"], ["line 700", T.LINE_700, "#38465C"], ["line 500", T.LINE_500, "#4E5F79"]]
	for k in lines.size():
		_swatch(Vector2(600 + k * 112, 250), lines[k][1], lines[k][0], lines[k][2], 104, 40)
	var golds := [["gold 300", T.GOLD_300, "#FFE08A"], ["gold 400", T.GOLD_400, "#FFC94A"], ["gold 500", T.GOLD_500, "#F5A623"], ["gold 600", T.GOLD_600, "#C97C10"], ["gold 700", T.GOLD_700, "#8A4E06"]]
	for k in golds.size():
		_swatch(Vector2(600 + k * 112, 322), golds[k][1], golds[k][0], golds[k][2], 104, 56)
	var texts := [["cream", T.CREAM, "#FFF6E2"], ["cream dim", T.CREAM_DIM, "#D9CCB4"], ["muted", T.MUTED, "#9AA6B8"]]
	for k in texts.size():
		_swatch(Vector2(600 + k * 112, 418), texts[k][1], texts[k][0], texts[k][2], 104, 40)
	var semantic := [["danger", T.DANGER, "#D8433A"], ["success", T.SUCCESS, "#57B14A"], ["info", T.INFO, "#4A86E8"], ["epic", T.EPIC, "#9B5DE5"]]
	for k in semantic.size():
		_swatch(Vector2(600 + k * 112, 494), semantic[k][1], semantic[k][0], semantic[k][2], 104, 40)

	_section("TYPE", "display for names, UI for everything read", Vector2(1180, 120), 380)
	_type_row(Vector2(1180, 158), "Display 42", "The castle fell", "LabelDisplay", 42)
	_type_row(Vector2(1180, 230), "Head 24", "Choose a card", "LabelHead", 24)
	_type_row(Vector2(1180, 276), "Body 19", "Archer towers fire 20% faster", "LabelBody", 19)
	_type_row(Vector2(1180, 310), "Small 15", "Waves cleared 4 of 20", "LabelSmall", 15)
	_type_row(Vector2(1180, 340), "Micro 12", "EPIC  ·  TOWER", "LabelMicro", 12)
	_type_row(Vector2(1180, 370), "Numeral 22", "12,450", "LabelNumeral", 22)
	_type_row(Vector2(1180, 406), "Numeral big 30", "85/85", "LabelNumeralBig", 30)

	_section("SHAPE", "one light from the top left: a lit top edge, a dark lip under it", Vector2(40, 360), 520)
	var radii := [["chip 8", 8], ["button 12", 12], ["panel 16", 16], ["tile 18", 18], ["cta 26", 26]]
	for k in radii.size():
		var p := Panel.new()
		var st := StyleBoxFlat.new()
		st.bg_color = T.INK_700
		st.border_color = T.LINE_500
		st.set_border_width_all(2)
		st.set_corner_radius_all(radii[k][1])
		p.add_theme_stylebox_override("panel", st)
		p.position = Vector2(40 + k * 100, 400)
		p.size = Vector2(64, 64)
		_root.add_child(p)
		_label(radii[k][0], Vector2(40 + k * 100, 470), "LabelMicro")

	_label("SPACE", Vector2(40, 504), "LabelMicro")
	_label("4 · 8 · 12 · 16 · 24 · 32 · 48", Vector2(40, 526), "LabelBody")
	_label("TAP", Vector2(300, 504), "LabelMicro")
	_label("56 min  ·  44 for HUD corners", Vector2(300, 526), "LabelBody")
	_label("STROKE", Vector2(40, 562), "LabelMicro")
	_label("2 hairline  ·  3 strong  ·  6 lip under a chunky button", Vector2(40, 584), "LabelBody")

	_section("THE WORLD KEEPS THESE", "ui never invents a green or a sand that is not here", Vector2(600, 600), 560)
	var world := [["grass", T.WORLD_GRASS, "#5FA83E"], ["sand", T.WORLD_SAND, "#E8CE93"], ["stone", T.WORLD_STONE, "#C4AE84"], ["roof", T.WORLD_ROOF, "#C72B29"], ["water", T.WORLD_WATER, "#3E7BC4"], ["sky", T.WORLD_SKY, "#6FB6E8"]]
	for k in world.size():
		_swatch(Vector2(600 + k * 92, 636), world[k][1], world[k][0], world[k][2], 84, 40)

	_section("RULES OF USE", "", Vector2(600, 728), 560)
	var rules := [
		"Gold is one action, a value, or the logo. Never body text.",
		"Red is damage and destruction only. One red headline: the castle falls.",
		"Green is a good number, never a button face.",
		"A panel is flat navy: one line, one shadow, no gradient.",
		"Locked is dimmed, a lock, and Soon. Live has none of the three.",
		"Words on the world carry a 5 unit ink outline. On a panel, never.",
	]
	for k in rules.size():
		_label("%d    %s" % [k + 1, rules[k]], Vector2(600, 756 + k * 30), "LabelSmall")

	_section("CONTRAST", "on ink 800", Vector2(1180, 470), 380)
	var pairs := [["cream", "15.2 : 1"], ["cream dim", "10.3 : 1"], ["muted", "6.6 : 1"], ["gold 400", "10.7 : 1"], ["gold 500", "7.0 : 1"], ["danger light", "5.1 : 1"], ["epic text", "5.4 : 1"]]
	for k in pairs.size():
		_label(pairs[k][0], Vector2(1180, 506 + k * 26), "LabelBodyDim")
		_label(pairs[k][1], Vector2(1380, 506 + k * 26), "LabelNumeral")

	_label("Every pair above clears 4.5:1 at its stated size. The epic hue is a frame colour at 3.96:1, so text in it uses epic text.", Vector2(1180, 800), "LabelSmall", 380)


func _type_row(pos: Vector2, name: String, sample: String, variation: String, size: int) -> void:
	_label(name, pos + Vector2(0, -2), "LabelMicro")
	var l := Label.new()
	l.text = sample
	l.theme_type_variation = variation
	l.position = pos + Vector2(120, -8)
	l.add_theme_font_size_override("font_size", size)
	_root.add_child(l)


class LogoArt extends Control:
	func _draw() -> void:
		var font: Font = load(T.FONT_DISPLAY)
		var text := "Coinkeep"
		var fs := 96
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - tw) * 0.5
		var base := Vector2(x, 118)
		for i in range(7, 0, -1):
			var c: Color = T.GOLD_700.lerp(T.INK_950, float(i) / 7.0)
			draw_string(font, base + Vector2(0, i * 0.9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
		draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 14, T.INK_950)
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, T.GOLD_500)
		draw_string(font, base + Vector2(0, -3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * 0.97), T.GOLD_300)

		var rw := tw * 0.9
		var ry := 138.0
		var rx := (size.x - rw) * 0.5
		var pts := PackedVector2Array([
			Vector2(rx, ry), Vector2(rx + rw, ry), Vector2(rx + rw + 14, ry + 22),
			Vector2(rx + rw, ry + 44), Vector2(rx, ry + 44), Vector2(rx - 14, ry + 22)])
		draw_colored_polygon(pts, T.WORLD_ROOF)
		draw_polyline(PackedVector2Array([Vector2(rx, ry + 44), Vector2(rx + rw, ry + 44)]), T.DANGER_DEEP, 3)
		var tag := "DEFEND THE CASTLE, KEEP EVERY COIN"
		var tag_font: Font = load(T.FONT_UI_SEMIBOLD)
		var ts := 16
		var tag_w := tag_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		draw_string(tag_font, Vector2((size.x - tag_w) * 0.5, ry + 29), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, T.CREAM)
