class_name TitleScreen
extends Control
## The boot screen: the game's name, the threat tiers the content offers, and one Play button
## (T6.3). A run is started from here, so the game has a front door instead of dropping the
## player into a wave.
##
## The tiers are whatever `data/threats/` holds, sorted by tier, so a new threat is a data file
## and this screen grows a row (agents.md 2.1). The run for a tier is the first run whose
## `threat_tiers` covers it, also from data: nothing here names a run id.

## The tier the player has selected.
var tier: int = 0

var _list: VBoxContainer = null
var _buttons: Dictionary = {}
var _play: Button = null
var _settings: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.run_abandoned.connect(show_screen)
	show_screen()


## Show the title, with the board paused behind it.
func show_screen() -> void:
	visible = true
	UiState.modal_open = true
	_refresh_tiers()


func hide_screen() -> void:
	visible = false
	UiState.modal_open = false


func is_shown() -> bool:
	return visible


# --- build ------------------------------------------------------------------------------

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.07, 0.05, 0.72)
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
	column.add_child(UiKit.key_label("title.game.name", UiKit.SIZE_TITLE, UiKit.GOLD))
	column.add_child(UiKit.key_label("title.tagline", UiKit.SIZE_BODY, UiKit.DIM))
	column.add_child(UiKit.key_label("title.threat.label", UiKit.SIZE_SMALL, UiKit.DIM))
	_list = UiKit.vbox(8)
	column.add_child(_list)
	_play = UiKit.button("title.play", true, UiKit.SIZE_HEAD)
	_play.name = "Play"
	_play.custom_minimum_size = Vector2(0.0, UiKit.TOUCH + 8.0)
	_play.pressed.connect(_on_play)
	column.add_child(_play)
	_settings = UiKit.button("title.settings", false, UiKit.SIZE_BODY)
	_settings.name = "Settings"
	_settings.pressed.connect(_on_settings)
	column.add_child(_settings)


## One row per threat tier in the content, the selected one lit.
func _refresh_tiers() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	_buttons.clear()
	var data := _data()
	if data == null:
		return
	var ids: Array[StringName] = data.ids("threats")
	var tiers: Array[int] = []
	for id in ids:
		var threat := data.threats.get(id) as ThreatDef
		if threat != null and not tiers.has(threat.tier):
			tiers.append(threat.tier)
	tiers.sort()
	if tiers.is_empty():
		tiers.append(0)
	if not tiers.has(tier):
		tier = tiers[0]
	for value in tiers:
		var row := UiKit.button(_threat_key(value), false, UiKit.SIZE_BODY)
		row.name = "Threat%d" % value
		row.pressed.connect(_on_tier.bind(value))
		_list.add_child(row)
		_buttons[value] = row
		_style_row(row, value == tier)


func _threat_key(value: int) -> String:
	var data := _data()
	if data == null:
		return "title.threat.label"
	for id in data.ids("threats"):
		var threat := data.threats.get(id) as ThreatDef
		if threat != null and threat.tier == value:
			return threat.name_key
	return "title.threat.label"


func _on_tier(value: int) -> void:
	tier = value
	for key in _buttons:
		_style_row(_buttons[key] as Button, int(key) == tier)


## The selected tier is lit; the rest sit in the panel's own colour.
func _style_row(row: Button, selected: bool) -> void:
	var base := UiKit.LEAF if selected else UiKit.INK_SOFT
	row.add_theme_stylebox_override("normal", UiKit.button_style(base))
	row.add_theme_stylebox_override("hover", UiKit.button_style(base.lightened(0.08)))
	row.add_theme_stylebox_override("pressed", UiKit.button_style(base.darkened(0.12)))
	row.add_theme_stylebox_override("focus", UiKit.button_style(base))
	row.add_theme_color_override("font_color", UiKit.INK if selected else UiKit.PAPER)
	row.add_theme_color_override("font_hover_color", UiKit.INK if selected else UiKit.PAPER)


## The run that plays this tier: the first run whose threat_tiers covers it, by sorted id so
## the choice never depends on scan order.
func _run_for_tier(value: int) -> StringName:
	var data := _data()
	if data == null:
		return &""
	for id in data.ids("runs"):
		var run := data.runs.get(id) as RunDef
		if run == null:
			continue
		if run.threat_tiers.is_empty() or run.threat_tiers.has(value):
			return id
	return &""


## The content registry, looked up by path rather than by its autoload name: a `--script` run
## compiles before the autoloads are registered as identifiers (the same reason the world
## looks `Game` up by path).
func _data() -> Node:
	return get_node_or_null("/root/Data")


## The settings screen sits on top of the title, so the title steps aside and comes back
## when the screen closes (T7.3).
func _on_settings() -> void:
	var screen := get_node_or_null("../Settings")
	if screen == null or not screen.has_method("show_screen"):
		return
	hide_screen()
	if screen.has_signal("closed"):
		screen.closed.connect(show_screen, CONNECT_ONE_SHOT)
	screen.show_screen()


func _on_play() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return
	var run_id := _run_for_tier(tier)
	if run_id == &"":
		push_error("title: no run in data/runs plays threat tier %d" % tier)
		return
	if game.start_run(run_id, tier):
		hide_screen()
