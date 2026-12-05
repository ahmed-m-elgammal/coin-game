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
	backdrop.color = Color(0.04, 0.07, 0.05, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self, backdrop, false)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self, center, false)

	var panel := UiKit.panel(UiKit.INK, 20)
	panel.custom_minimum_size = Vector2(420.0, 0.0)
	center.add_child(panel)

	var column := UiKit.vbox(14)
	panel.add_child(column)
	column.add_child(UiKit.key_label("settings.title", UiKit.SIZE_HEAD, UiKit.GOLD))

	_language = UiKit.button("settings.language.en", false, UiKit.SIZE_BODY)
	_language.name = "Language"
	_language.custom_minimum_size = Vector2(0.0, UiKit.TOUCH)
	_language.pressed.connect(_on_language)
	column.add_child(_row("settings.language", _language))

	_sound = _switch("Sound", _on_sound)
	column.add_child(_row("settings.sound", _sound))
	_music = _switch("Music", _on_music)
	column.add_child(_row("settings.music", _music))
	_haptics = _switch("Haptics", _on_haptics)
	column.add_child(_row("settings.haptics", _haptics))
	_battery = _switch("Battery", _on_battery)
	column.add_child(_row("settings.battery", _battery))
	_shake = _switch("Shake", _on_shake)
	column.add_child(_row("settings.shake", _shake))
	_flashing = _switch("Flashing", _on_flashing)
	column.add_child(_row("settings.flashing", _flashing))

	var back := UiKit.button("settings.back", true, UiKit.SIZE_BODY)
	back.name = "Back"
	back.custom_minimum_size = Vector2(0.0, UiKit.TOUCH + 8.0)
	back.pressed.connect(_on_back)
	column.add_child(back)
	refresh()


## A labelled row: the setting's name on the left, its control on the right.
func _row(label_key: String, control: Control) -> HBoxContainer:
	var row := UiKit.hbox(12)
	var label := UiKit.key_label(label_key, UiKit.SIZE_BODY, UiKit.PAPER)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
	return row


func _switch(node_name: String, handler: Callable) -> Button:
	var node := UiKit.switch_button(52)
	node.name = node_name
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
			UiKit.set_switch(_shake, services.settings.shake, UiKit.LEAF)
		if _flashing != null:
			UiKit.set_switch(_flashing, services.settings.flashing, UiKit.LEAF)
	if sfx == null:
		return
	if _sound != null:
		UiKit.set_switch(_sound, not sfx.muted, UiKit.PAPER)
	if _music != null:
		UiKit.set_switch(_music, sfx.music_on, UiKit.GOLD)
	if _haptics != null:
		UiKit.set_switch(_haptics, sfx.haptics_on, UiKit.LEAF)
	if _battery != null:
		UiKit.set_switch(_battery, sfx.battery_saver, UiKit.LEAF)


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
