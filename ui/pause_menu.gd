class_name PauseMenu
extends Control
## Pause, from the HUD's pause button: Resume, Settings, Quit run (with a confirm). It stops
## the tree (`get_tree().paused`), so the simulation, the world and every tween stand still,
## and holds `UiState.modal_open` so no tap reaches the board. It owns nothing else: Quit
## calls `Game.abandon_run()`, the same call the title uses, and a quit run banks nothing.

signal resumed
## The menu is up and the tree is paused, so anything else on screen can step aside.
signal opened

var _modal: GModal = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_open() -> bool:
	return _modal != null


## Pause the run and show the menu.
func open() -> void:
	if _modal != null:
		return
	get_tree().paused = true
	_hold_stick(true)
	_show_main()
	opened.emit()


func _show_main() -> void:
	_clear()
	_modal = GModal.make("pause.title")
	_modal.body.add_child(_button("pause.resume", GButton.Kind.PRIMARY, resume, "Resume"))
	var row := HBoxContainer.new()
	row.name = "SoundRow"
	row.add_theme_constant_override("separation", 14)
	for t in [_toggle("settings.music", "MusicToggle", "music"), _toggle("settings.sound", "SoundToggle", "sound")]:
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_font_size_override("font_size", 14)
		row.add_child(t)
	_modal.body.add_child(row)
	_modal.body.add_child(_button("pause.settings", GButton.Kind.SECONDARY, _on_settings, "SettingsButton"))
	_modal.body.add_child(_button("pause.quit", GButton.Kind.DANGER, _show_confirm, "Quit"))
	_add(_modal)


func _show_confirm() -> void:
	_clear()
	_modal = GModal.make("pause.quit.title")
	var body := Label.new()
	UiKit.used_keys.append("pause.quit.body")
	body.text = Loc.key("pause.quit.body")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal.body.add_child(body)
	_modal.body.add_child(_button("pause.quit.confirm", GButton.Kind.DANGER, _quit, "ConfirmQuit"))
	_modal.body.add_child(_button("pause.cancel", GButton.Kind.SECONDARY, _show_main, "Cancel"))
	_add(_modal)


func resume() -> void:
	_clear()
	get_tree().paused = false
	UiState.modal_open = false
	_hold_stick(false)
	visible = false
	resumed.emit()


func _quit() -> void:
	_clear()
	get_tree().paused = false
	UiState.modal_open = false
	_hold_stick(false)
	visible = false
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.abandon_run()


func _on_settings() -> void:
	var screen := get_node_or_null("../../Settings")
	if screen == null or not screen.has_method("show_screen"):
		return
	_clear()
	# the settings screen must keep running while the tree is paused
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	if screen.has_signal("closed"):
		screen.closed.connect(_back_from_settings.bind(screen), CONNECT_ONE_SHOT)
	screen.show_screen()


func _back_from_settings(screen: Node) -> void:
	screen.process_mode = Node.PROCESS_MODE_INHERIT
	UiState.modal_open = true
	_show_main()


## A sound row in the pause menu: "Music On". Pressing it flips the setting and rewrites the row.
func _toggle(key: String, node_name: String, what: String) -> GButton:
	var b := _button(key, GButton.Kind.SECONDARY, func(): pass, node_name)
	UiKit.used_keys.append(key)
	UiKit.used_keys.append("settings.on")
	UiKit.used_keys.append("settings.off")
	var refresh := func():
		var sfx := get_node_or_null("/root/Sfx")
		if sfx == null:
			return
		var on: bool = sfx.music_on if what == "music" else not sfx.muted
		b.text = "%s %s" % [Loc.key(key), Loc.key("settings.on" if on else "settings.off")]
	for c in b.pressed.get_connections():
		b.pressed.disconnect(c["callable"])
	b.pressed.connect(func():
		var sfx := get_node_or_null("/root/Sfx")
		if sfx != null:
			if what == "music":
				sfx.toggle_music()
			else:
				sfx.toggle_muted()
		refresh.call())
	refresh.call()
	return b


func _button(key: String, kind: GButton.Kind, handler: Callable, node_name: String) -> GButton:
	var b := GButton.make(key, kind)
	b.name = node_name
	b.pressed.connect(handler)
	return b


func _add(modal: GModal) -> void:
	visible = true
	add_child(modal)


func _clear() -> void:
	if _modal != null:
		_modal.queue_free()
		_modal = null


## The touch stick draws above the HUD and does not update while the tree is paused, so it is
## hidden for the length of the pause and gets its own visibility back on the next frame.
func _hold_stick(hold: bool) -> void:
	var stick := get_node_or_null("../../TouchStick") as CanvasItem
	if stick != null and hold:
		stick.visible = false
