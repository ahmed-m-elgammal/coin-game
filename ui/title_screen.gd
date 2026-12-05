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
	var ambience := TitleAmbience.new()
	ambience.name = "Ambience"
	add_child(ambience)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	UiKit.full_rect(self, margin, false)

	var column := UiKit.vbox(0)
	margin.add_child(column)
	var logo := TitleLogo.new()
	logo.name = "Logo"
	column.add_child(logo)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	var play_row := MarginContainer.new()
	play_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_row.add_theme_constant_override("margin_left", 6)
	play_row.add_theme_constant_override("margin_right", 6)
	_play = GameButton.make("title.play", true, 40, GameButton.Mark.PLAY)
	_play.name = "Play"
	_play.custom_minimum_size = Vector2(0.0, 92.0)
	_play.pressed.connect(_on_play)
	play_row.add_child(_play)
	column.add_child(play_row)

	# settings is a gear in the corner of the world, not a row of the menu
	_settings = GameButton.make("", false, 20, GameButton.Mark.GEAR)
	_settings.name = "Settings"
	_settings.custom_minimum_size = Vector2(52.0, 52.0)
	_settings.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_settings.offset_left = -52.0
	_settings.offset_bottom = 52.0
	_settings.offset_top = 0.0
	_settings.offset_right = 0.0
	_settings.pressed.connect(_on_settings)
	add_child(_settings)


## The tier is chosen in data: with one threat tier in the content there is nothing to pick,
## so the screen shows no selector and plays the lowest tier. A second tier file brings a
## real mode picker back.
func _refresh_tiers() -> void:
	var data := _data()
	if data == null:
		return
	var tiers: Array[int] = []
	for id in data.ids("threats"):
		var threat := data.threats.get(id) as ThreatDef
		if threat != null and not tiers.has(threat.tier):
			tiers.append(threat.tier)
	tiers.sort()
	if not tiers.is_empty() and not tiers.has(tier):
		tier = tiers[0]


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
