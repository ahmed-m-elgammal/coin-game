class_name SettingsScreen
extends Control
## The settings screen (T7.3): language, sound, music, vibration and battery saver.
##
## Every row reads the live state from `Sfx` and `Services`, and every press writes through
## them, so the file and the mixer never disagree. The screen holds no setting of its own.
##
## Language is English only at launch (D5): the row is a button that cycles the languages
## `Settings.LANGUAGES` lists, and it shows the current one through its own translation key,
## so adding Spanish is one row in that list plus one column in `strings.csv`.

## The player closed the screen, so whoever opened it can come back.
signal closed

var _language: Button = null
var _sound: Button = null
var _music: Button = null
var _haptics: Button = null
var _battery: Button = null
var _shake: Button = null
var _flashing: Button = null
var _panel: PanelContainer = null
var _scroll: ScrollContainer = null
var _grid: GridContainer = null
var _back: Button = null

const MARGIN := 12
## Window heights under this use the compact row; 44 px is the smallest comfortable touch target.
const SHORT_HEIGHT := 420.0
const COMPACT_ROW := 44.0
## Height the title, the Back button and the board's padding take, in px.
const CHROME_HEIGHT := 110.0
const PANEL_MAX_WIDTH := 900.0
const COLUMN_MIN_WIDTH := 200.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_signal("settings_changed"):
		services.settings_changed.connect(refresh)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_signal("settings_changed"):
		sfx.settings_changed.connect(refresh)
	visible = false


func show_screen() -> void:
	visible = true
	UiState.modal_open = true
	refresh()


func hide_screen() -> void:
	visible = false
	UiState.modal_open = false


func is_shown() -> bool:
	return visible


# --- build ------------------------------------------------------------------------------

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.039, 0.055, 0.086, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self, backdrop, false)

	var center := MarginContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		center.add_theme_constant_override("margin_" + side, MARGIN)
	UiKit.full_rect(self, center, false)

	# A gold-edged board, the same look as the lobby's tiles, sized to the window.
	_panel = UiKit.panel(UiKit.INK, 22)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box != null:
		box.border_color = UiKit.GOLD
		box.set_border_width_all(3)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(_panel)

	var column := UiKit.vbox(12)
	_panel.add_child(column)
	var header := UiKit.hbox(12)
	column.add_child(header)
	var title := UiKit.key_label("settings.title", UiKit.SIZE_HEAD, UiKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)

	_language = UiKit.button("settings.language.en", false, UiKit.SIZE_BODY)
	_language.name = "Language"
	_language.custom_minimum_size = Vector2(0.0, UiKit.TOUCH)
	_language.pressed.connect(_on_language)
	_grid.add_child(_row("settings.language", _language))

	_sound = _switch("Sound", _on_sound)
	_grid.add_child(_row("settings.sound", _sound))
	_music = _switch("Music", _on_music)
	_grid.add_child(_row("settings.music", _music))
	_haptics = _switch("Haptics", _on_haptics)
	_grid.add_child(_row("settings.haptics", _haptics))
	_battery = _switch("Battery", _on_battery)
	_grid.add_child(_row("settings.battery", _battery))
	_shake = _switch("Shake", _on_shake)
	_grid.add_child(_row("settings.shake", _shake))
	_flashing = _switch("Flashing", _on_flashing)
	_grid.add_child(_row("settings.flashing", _flashing))

	var back := UiKit.button("settings.back", true, UiKit.SIZE_BODY)
	back.name = "Back"
	back.custom_minimum_size = Vector2(150.0, UiKit.TOUCH)
	back.pressed.connect(_on_back)
	_back = back
	header.add_child(back)
	resized.connect(_fit)
	_fit()
	_fit.call_deferred()
	refresh()


## Two columns when the window is wide, one when it is narrow; the board never passes the
## window, and the list scrolls if even that is too small.
func _fit() -> void:
	if _panel == null or _grid == null:
		return
	var avail := size - Vector2(MARGIN * 2.0, MARGIN * 2.0)
	# As many columns as the height needs to show every row without scrolling, as many as
	# the width allows (a column is never narrower than COLUMN_MIN_WIDTH).
	# Rows shrink to the smallest touch size (COMPACT_ROW) when the window is short.
	var row_h := UiKit.TOUCH
	if avail.y < SHORT_HEIGHT:
		row_h = COMPACT_ROW
	for node: Control in [_language, _sound, _music, _haptics, _battery, _shake, _flashing, _back]:
		if node != null:
			node.custom_minimum_size.y = row_h
	for node: Control in [_sound, _music, _haptics, _battery, _shake, _flashing]:
		if node != null:
			node.custom_minimum_size.x = row_h
	var rows_fit := maxi(1, int((avail.y - CHROME_HEIGHT) / (row_h + 10.0)))
	var need := ceili(float(_grid.get_child_count()) / float(rows_fit))
	var room := maxi(1, int(avail.x / COLUMN_MIN_WIDTH))
	_grid.columns = clampi(need, 1, mini(room, 3))
	var width := minf(avail.x, PANEL_MAX_WIDTH)
	_panel.custom_minimum_size = Vector2(maxf(width, 0.0), 0.0)
	_panel.size = Vector2(width, 0.0)
	# The list asks for its full height, but never more than the window leaves after the title
	# and the Back button; past that it scrolls.
	var want := _grid.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(want, 0.0, maxf(avail.y - CHROME_HEIGHT, 80.0))


## A labelled row: the setting's name on the left, its control on the right.
func _row(label_key: String, control: Control) -> HBoxContainer:
	var row := UiKit.hbox(12)
	var label := UiKit.key_label(label_key, UiKit.SIZE_BODY, UiKit.PAPER)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
	return row


func _switch(node_name: String, handler: Callable) -> Button:
	var node := UiKit.switch_button(52)
	node.name = node_name
	node.set_meta("labelled", true)
	node.custom_minimum_size = Vector2(84.0, 52.0)
	var mark := node.get_node_or_null("Mark")
	if mark != null:
		mark.visible = false
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.pressed.connect(handler)
	return node


# --- state ------------------------------------------------------------------------------

## Paint every row from the live state, so a change made anywhere shows here.
func refresh() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	var services := get_node_or_null("/root/Services")
	if _language != null:
		var key := "settings.language.en"
		if services != null and services.settings != null:
			key = services.settings.language_key()
		_language.text = Loc.key(key)
	if services != null and services.settings != null:
		if _shake != null:
			UiKit.set_switch(_shake, services.settings.shake, UiKit.ACCENT)
		if _flashing != null:
			UiKit.set_switch(_flashing, services.settings.flashing, UiKit.ACCENT)
	if sfx == null:
		return
	if _sound != null:
		UiKit.set_switch(_sound, not sfx.muted, UiKit.PAPER)
	if _music != null:
		UiKit.set_switch(_music, sfx.music_on, UiKit.GOLD)
	if _haptics != null:
		UiKit.set_switch(_haptics, sfx.haptics_on, UiKit.ACCENT)
	if _battery != null:
		UiKit.set_switch(_battery, sfx.battery_saver, UiKit.ACCENT)


# --- intents ----------------------------------------------------------------------------

func _on_language() -> void:
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_method("next_language"):
		services.next_language()
	refresh()


func _on_sound() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.toggle_muted()
	refresh()


func _on_music() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.toggle_music()
	refresh()


func _on_haptics() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.set_haptics_on(not sfx.haptics_on)
	refresh()


func _on_battery() -> void:
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_method("set_battery_saver"):
		services.set_battery_saver(not services.settings.battery_saver)
	refresh()


func _on_shake() -> void:
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_method("set_shake"):
		services.set_shake(not services.settings.shake)
	refresh()


func _on_flashing() -> void:
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_method("set_flashing"):
		services.set_flashing(not services.settings.flashing)
	refresh()


func _on_back() -> void:
	hide_screen()
	closed.emit()
