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
var _tabs: LobbyTabs = null
var _settings: Button = null
var _logo: TitleLogo = null
var _crest: Control = null
var _side: BoxContainer = null
var _bottom: BoxContainer = null
var _prompt: Label = null
var _difficulty: Label = null
var _t := 0.0

## The side of the gear and the side tiles, in game units.
const SIDE_TILE := 56.0
## The difficulty label under the logo, in game units.
const DIFFICULTY_W := 200.0
const DIFFICULTY_H := 24.0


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

	# the logo: top centre, as wide as the room between the corners allows
	_logo = TitleLogo.new()
	_logo.name = "Logo"
	add_child(_logo)

	# the hero's crest, top left: the name and level of whoever will walk into the run
	_crest = HeroCrest.new()
	_crest.name = "Crest"
	add_child(_crest)

	# settings is a gear in the corner of the world, not a row of the menu
	_settings = GameButton.make("", false, 20, GameButton.Mark.GEAR)
	_settings.name = "Settings"
	_settings.custom_minimum_size = Vector2(SIDE_TILE, SIDE_TILE)
	_settings.pressed.connect(_on_settings)
	add_child(_settings)

	# the side menu: three tiles, locked until the systems behind them exist
	_side = BoxContainer.new()
	_side.name = "Side"
	_side.add_theme_constant_override("separation", 10)
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.add_child(MenuTile.make("title.tile.rewards", MenuTile.Icon.GIFT, true))
	# Daily is real: it opens the quests (docs/META.md 7)
	var daily := MenuTile.make("title.tile.daily", MenuTile.Icon.CALENDAR, false)
	daily.pressed.connect(_on_meta.bind(MetaScreen.Mode.QUESTS))
	_side.add_child(daily)
	_side.add_child(MenuTile.make("title.tile.achievements", MenuTile.Icon.TROPHY, true))
	add_child(_side)

	# the bottom menu
	_bottom = BoxContainer.new()
	_bottom.name = "Bottom"
	_bottom.add_theme_constant_override("separation", 10)
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(MenuTile.make("title.tile.shop", MenuTile.Icon.SHOP, true))
	# these three are real: the systems behind them are the profile, the levels and the heroes
	# (docs/META.md 5), and a tile is only unlocked when its screen exists
	for entry in [["title.tile.collection", MenuTile.Icon.CARDS, MetaScreen.Mode.COLLECTION],
			["title.tile.upgrade", MenuTile.Icon.UPGRADE, MetaScreen.Mode.UPGRADE],
			["title.tile.heroes", MenuTile.Icon.HEROES, MetaScreen.Mode.HEROES],
			["title.tile.bestiary", MenuTile.Icon.BESTIARY, MetaScreen.Mode.BESTIARY]]:
		var tile := MenuTile.make(entry[0], entry[1], false)
		tile.pressed.connect(_on_meta.bind(entry[2]))
		_bottom.add_child(tile)
	add_child(_bottom)

	# the one dominant action
	_play = GameButton.make("title.play", true, 44, GameButton.Mark.PLAY)
	_play.name = "Play"
	_play.pressed.connect(_on_play)
	add_child(_play)

	# upright: the bottom tab bar replaces the two tile rows
	_tabs = LobbyTabs.new()
	_tabs.name = "Tabs"
	_tabs.tab_pressed.connect(_on_tab)
	add_child(_tabs)

	# a soft prompt over the board
	UiKit.used_keys.append("title.prompt")
	_prompt = UiKit.outlined(UiKit.label(Loc.key("title.prompt"), 17, Color(1.0, 0.97, 0.88)))
	_prompt.name = "Prompt"
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# the Play button already says it; the line was a second copy and ran off the edge at 1920
	_prompt.visible = false
	add_child(_prompt)

	# the difficulty being played, a plain label (no tabs while there is one tier)
	_difficulty = UiKit.outlined(UiKit.label("", UiKit.SIZE_SMALL + 1, UiKit.GOLD))
	_difficulty.name = "Difficulty"
	_difficulty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_difficulty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_difficulty)

	resized.connect(_layout)
	# Play's own minimum can change after the first pass (font, state): lay out again then
	_play.minimum_size_changed.connect(_layout.call_deferred)
	_layout()


## Lay the pieces out for the shape of the screen. Every piece is anchored to an edge or a
## corner and sized from the room it has, so the same code serves a phone on its side, a
## tablet, a desktop window and an upright phone. A wide frame puts the side menu down the
## left edge and Play at the bottom right; a tall frame stacks the menus above a full-width Play.
func _layout() -> void:
	if _play == null:
		return
	var w := size.x
	var h := size.y
	var wide := w >= h * 1.15
	var gap := 10.0
	var unit := clampf(minf(w, h * 1.7) / 812.0, 0.7, 1.6)
	var tile_h := (MenuTile.TILE + 20.0)
	# the gear, top right
	# never narrower than the button's own minimum, or it pokes past the safe edge
	var gear := maxf(SIDE_TILE * 0.8, 56.0)
	_set_box(_settings, Vector2(w - gear, 0.0), Vector2(gear, gear))
	# the crest, top left
	var crest_size := Vector2(minf(200.0, w * 0.4), 52.0)
	_set_box(_crest, Vector2.ZERO, crest_size)
	# Play
	var play_size := Vector2(clampf(w * 0.30, 200.0, 330.0), clampf(h * 0.22, 66.0, 104.0))
	var tabs_h := LobbyTabs.HEIGHT
	if not wide:
		play_size = Vector2(w - 2.0 * gap, 76.0)
	_tabs.visible = not wide
	_bottom.visible = wide
	_side.visible = wide
	if wide:
		# the button never draws narrower or shorter than its own minimum, so size to that or it pokes out
		var play_min := _play.get_combined_minimum_size()
		play_size = Vector2(maxf(play_size.x, play_min.x), maxf(play_size.y, play_min.y))
		# Play breathes by up to 2.5% about its centre: keep that growth inside the safe edge too
		var breathe := Vector2(ceilf(play_size.x * 0.0125) + 1.0, ceilf(play_size.y * 0.0125) + 1.0)
		_set_box(_play, Vector2(w - play_size.x - breathe.x, h - play_size.y - breathe.y), play_size)
	else:
		_set_box(_tabs, Vector2(0.0, h - tabs_h), Vector2(w, tabs_h))
		_set_box(_play, Vector2(gap, h - tabs_h - gap - play_size.y), play_size)
	# the bottom menu
	var row_w := 5.0 * MenuTile.TILE + 4.0 * gap
	if wide:
		_bottom.vertical = false
		# the row starts right of the side column and ends clear of Play: on a short, narrow
		# landscape screen it starts closer to the column and the tiles sit closer together
		var row_x := MenuTile.TILE + 3.0 * gap
		var tgap := gap
		var room := _play.position.x - 6.0
		if row_x + row_w > room:
			row_x = MenuTile.TILE + 6.0
			tgap = clampf((room - row_x - 5.0 * MenuTile.TILE) / 4.0, 3.0, gap)
			row_w = 5.0 * MenuTile.TILE + 4.0 * tgap
		_bottom.add_theme_constant_override("separation", int(tgap))
		_set_box(_bottom, Vector2(row_x, h - tile_h), Vector2(row_w, tile_h))
	else:
		_set_box(_bottom, Vector2(0.0, h - play_size.y - gap - tile_h), Vector2(row_w, tile_h))
	# the side menu
	if wide:
		_side.vertical = true
		var col_h := 3.0 * tile_h + 2.0 * gap
		_set_box(_side, Vector2(0.0, minf(h - col_h - gap, maxf(crest_size.y + gap, (h - col_h) * 0.5))), Vector2(MenuTile.TILE, col_h))
	else:
		# upright: a column on the right edge, under the gear, clear of the tab bar and Play
		_side.vertical = true
		var col_h2 := 3.0 * tile_h + 2.0 * gap
		_set_box(_side, Vector2(w - MenuTile.TILE - 4.0, maxf(gear + gap, minf(crest_size.y + gap + w * 0.92 * (150.0 / 340.0) + gap, _play.position.y - DIFFICULTY_H - 6.0 - col_h2))), Vector2(MenuTile.TILE, col_h2))
	# the logo: centred, between the crest and the gear
	var logo_w := clampf(w * (0.38 if wide else 0.92), 240.0, 520.0)
	var logo_h := logo_w * (150.0 / 340.0)
	var logo_y := 4.0 if wide else crest_size.y + gap
	_set_box(_logo, Vector2((w - logo_w) * 0.5, logo_y), Vector2(logo_w, logo_h))
	# the tier label sits right above Play, so it reads as Play's label and not as a caption
	_set_box(_difficulty, Vector2(_play.position.x + (play_size.x - DIFFICULTY_W) * 0.5, _play.position.y - DIFFICULTY_H - 22.0), Vector2(DIFFICULTY_W, DIFFICULTY_H))
	# the prompt, over the board's lower middle
	var prompt_w := play_size.x
	_set_box(_prompt, Vector2(w * 0.5 - prompt_w * 0.5, _play.position.y - 30.0), Vector2(prompt_w, 26.0))
	if unit < 0.0:
		return


func _set_box(node: Control, at: Vector2, box: Vector2) -> void:
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.position = at
	node.size = box


func _process(delta: float) -> void:
	if not visible or _prompt == null:
		return
	_t += delta
	_prompt.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(_t * 2.4))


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
	# one non-interactive label for the tier being played; it becomes a picker when a second
	# tier exists (the tier workstream decides that)
	if _difficulty != null:
		var def := _threat_for(data, tier)
		_difficulty.text = Loc.key(def.name_key) if def != null and def.name_key != "" else ""
		_difficulty.visible = _difficulty.text != ""


func _threat_for(data: Node, value: int) -> ThreatDef:
	# Data.threats is keyed by tier
	return data.threats.get(value) as ThreatDef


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


func _on_tab(tab: StringName) -> void:
	match tab:
		&"heroes":
			_on_meta(MetaScreen.Mode.HEROES)
		&"cards":
			_on_meta(MetaScreen.Mode.COLLECTION)
		&"upgrade":
			_on_meta(MetaScreen.Mode.UPGRADE)
		&"daily":
			_on_meta(MetaScreen.Mode.QUESTS)
		&"more":
			_show_more()


## The systems that are not built yet, listed once, locked, with no counters.
func _show_more() -> void:
	var modal := GModal.make("title.tab.more")
	# the bestiary is real: it opens the roster
	UiKit.used_keys.append("title.tile.bestiary")
	var bestiary := Button.new()
	bestiary.name = "Bestiary"
	bestiary.theme_type_variation = &"BtnSecondary"
	bestiary.text = Loc.key("title.tile.bestiary")
	bestiary.custom_minimum_size = Vector2(0.0, 48.0)
	bestiary.pressed.connect(func():
		modal.close()
		_on_meta(MetaScreen.Mode.BESTIARY))
	modal.body.add_child(bestiary)
	for key in ["title.tile.rewards", "title.tile.achievements", "title.tile.shop"]:
		UiKit.used_keys.append(key)
		UiKit.used_keys.append("title.soon")
		var row := Button.new()
		row.theme_type_variation = &"BtnLocked"
		row.text = "%s   %s" % [Loc.key(key), Loc.key("title.soon")]
		row.disabled = true
		row.custom_minimum_size = Vector2(0.0, 48.0)
		modal.body.add_child(row)
	var close := Button.new()
	close.theme_type_variation = &"BtnSecondary"
	UiKit.used_keys.append("meta.back")
	close.text = Loc.key("meta.back")
	close.custom_minimum_size = Vector2(0.0, 48.0)
	close.pressed.connect(modal.close)
	modal.body.add_child(close)
	add_child(modal)


## Open one of the meta screens from outside the title (the run end's Upgrade button).
func open_mode(which: int) -> void:
	_on_meta(which)


func _on_meta(which: int) -> void:
	var screen := get_node_or_null("../Meta")
	if screen == null or not screen.has_method("show_mode"):
		return
	hide_screen()
	if screen.has_signal("closed"):
		screen.closed.connect(show_screen, CONNECT_ONE_SHOT)
	screen.show_mode(which)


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
