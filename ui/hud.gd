class_name Hud
extends Control
## The in-run heads up display: coins, the wave, the castle's health and the build button
## (T6.1, T6.5).
##
## It reads `Game.state` and writes labels, and it writes a label only when the number behind
## it changed. That is the same rule `render/labels.gd` follows (T5.5): a `Label` whose text is
## set every frame reshapes its text server buffer every frame, and on a phone that is a
## measurable share of a 16.6 ms budget for a number that moved by zero.
##
## Every word comes from `UiKit.key_label`, so every one of them is a `tr()` key that exists in
## `data/i18n/strings.csv` (agents.md 5), and `writes` counts the label writes so a test can
## hold the budget.
##
## It also owns the two haptics the port plan asks for (3.2): the castle taking damage and a
## boss going down. Both are read as changes in the state, so no event plumbing is needed and
## the world keeps the events it drains.

## How many label writes the HUD has done since it was built. A test asserts this stays put
## across frames where nothing changed.
var writes: int = 0

## The counter climbs to the truth instead of jumping to it: a collection ticks up over a
## few frames, which is the whole reason the coin exists as a feeling and not a number. A
## spend snaps down on the same frame, because a drop is a fact the player just chose, not a
## thing to watch. The slowest the tick may move, in coins a second, so a +2 pickup lands in
## a beat and not a crawl.
const COIN_TICK_MIN := 24.0

## The top bar's height in design units. A landscape phone is 375 tall, so the bar is a touch
## target and no more: the board is the thing the screen is for.
const BAR_HEIGHT := 48.0

## The scrim the bar sits on: black under the bar, gone by this height. The bar has no panel, so
## this is what keeps the numbers readable over forest as well as over grass.
const SCRIM_HEIGHT := 110.0

## Mark sizes on the bar, in design units. A mark is a silhouette beside a number, never a panel
## behind it: a panel behind a number is what reads as a toolbar.
const COIN_MARK := 26
const CASTLE_MARK := 20

## The pause glyph, and the box it is pressed in. The box is the touch target and keeps its size
## even though the glyph inside it is smaller than a thumb.
const PAUSE_GLYPH := 26
const PAUSE_BOX := 44.0

var _coins: Label = null
var _wave: Label = null
var _hp: Label = null
var _hp_bar: ProgressBar = null
var _build: Button = null
var _active: Button = null
var _sweep: CooldownSweep = null
var _pause_btn: Button = null
var _pause_menu: PauseMenu = null
var _hp_box: Control = null
var _scrim: TextureRect = null

var _coins_shown: float = -1.0
var _last_coins_text: String = ""
var _last_wave_text: String = ""
var _last_hp_text: String = ""
var _last_hp_frac: float = -1.0
var _last_base_hp: float = -1.0
var _last_bosses: int = -1
var _last_active_cd: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar()
	_build_build_button()
	_build_active_button()
	_build_pause()
	visible = false
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.run_started.connect(_on_run_started)
		game.run_ended.connect(_on_run_ended)
		game.run_abandoned.connect(_on_run_abandoned)
	var sfx := get_node_or_null("/root/Sfx")
	set_process(true)


func _process(delta: float) -> void:
	if not visible:
		return
	var game := get_node_or_null("/root/Game")
	if game == null or game.state == null:
		return
	_sync(game.state, delta)


# --- build ------------------------------------------------------------------------------

func _build_bar() -> void:
	# the bar sits on the world: what buys the contrast is a scrim, not a panel behind the
	# numbers, because a panel has an edge and an edge is what reads as a toolbar
	var scrim := UiKit.scrim(SCRIM_HEIGHT)
	scrim.name = "TopScrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	scrim.offset_bottom = SCRIM_HEIGHT
	_scrim = scrim
	add_child(scrim)
	var top := UiKit.hbox(8)
	top.name = "TopBar"
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 0.0
	top.offset_right = 0.0
	top.offset_top = 0.0
	top.offset_bottom = BAR_HEIGHT
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(top)

	_coins = UiKit.outlined(UiKit.label(Loc.num(0.0), UiKit.SIZE_HEAD, UiKit.GOLD))
	top.add_child(UiKit.stat(UiKit.ICON_COIN, _coins, null, COIN_MARK))

	# the wave has no mark: the centre line says it in words, and the one glyph that could stand
	# for it is a crowd of figures, which reads as people
	_wave = UiKit.outlined(UiKit.key_label("hud.wave.count", UiKit.SIZE_BODY, UiKit.PAPER, {"n": 1, "total": 1}))
	top.add_child(_wave)

	_hp = UiKit.outlined(UiKit.key_label("hud.castle.hp", UiKit.SIZE_BODY, UiKit.PAPER, {"n": 1, "max": 1}))
	_hp_bar = UiKit.bar(UiKit.BLOOD, 14)
	_hp_bar.custom_minimum_size = Vector2(64.0, 14.0)
	_hp_box = _hp_bar
	_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var castle := UiKit.stat(UiKit.ICON_CASTLE, _hp, _hp_bar, CASTLE_MARK, 6, true)
	castle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(castle)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	# pause: the glyph and nothing else, inside a box that keeps the touch target the glyph is
	# too small to be on its own
	_pause_btn = Button.new()
	_pause_btn.name = "PauseButton"
	_pause_btn.flat = true
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.custom_minimum_size = Vector2(PAUSE_BOX, PAUSE_BOX)
	_pause_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pause_btn.tooltip_text = Loc.key("hud.pause")
	UiKit.used_keys.append("hud.pause")
	var glyph := UiKit.icon(UiKit.ICON_PAUSE, PAUSE_GLYPH)
	glyph.set_anchors_preset(Control.PRESET_CENTER)
	glyph.offset_left = -PAUSE_GLYPH * 0.5
	glyph.offset_top = -PAUSE_GLYPH * 0.5
	glyph.offset_right = PAUSE_GLYPH * 0.5
	glyph.offset_bottom = PAUSE_GLYPH * 0.5
	_pause_btn.add_child(glyph)
	_pause_btn.pressed.connect(func(): _pause_menu.open())
	top.add_child(_pause_btn)
	resized.connect(_fit_bar)
	_fit_bar()
	_fit_bar.call_deferred()


## A narrow screen drops the health bar (the number beside it says the same thing) so the
## numbers and the pause button are never clipped.
func _fit_bar() -> void:
	# the scrim runs from the top of the screen, not from the top of the safe area: started at the
	# safe area it ends in a hard line under the notch, which is the one thing a scrim must not do
	if _scrim != null:
		# the scrim reaches the edges of the screen, not the edges of the safe area: inset to the
		# safe area it stops short on all four sides, and a scrim that stops short is a panel
		var inset := global_position
		var right := get_viewport_rect().size.x - (inset.x + size.x)
		_scrim.offset_left = -inset.x
		_scrim.offset_right = right
		_scrim.offset_top = -inset.y
		_scrim.offset_bottom = SCRIM_HEIGHT - inset.y
	var narrow := size.x < 520.0
	if _hp_bar != null:
		_hp_bar.visible = not narrow
		_hp_bar.custom_minimum_size.x = 64.0


func _build_pause() -> void:
	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)


## The build button: the other thumb's control (port plan 3.2). It walks the hero to the
## nearest plot the run can pay for, which is the same intent a tap on that plot sends.
func _build_build_button() -> void:
	_build = UiKit.button("hud.build", true, UiKit.SIZE_BODY)
	_build.name = "BuildButton"
	_build.anchor_left = 1.0
	_build.anchor_top = 1.0
	_build.anchor_right = 1.0
	_build.anchor_bottom = 1.0
	_build.offset_left = -144.0
	_build.offset_top = -124.0
	_build.offset_right = -24.0
	_build.offset_bottom = -24.0
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		_build.remove_theme_stylebox_override(st)
	_build.theme_type_variation = &"BtnPrimary"
	_build.pressed.connect(_on_build_pressed)
	add_child(_build)


# --- values -----------------------------------------------------------------------------

func _sync(st: SimState, delta: float = 1.0 / 60.0) -> void:
	if st.player == null:
		return
	var target: float = st.player.coins
	if _coins_shown < 0.0 or target < _coins_shown:
		_coins_shown = target
	elif target > _coins_shown:
		var step: float = maxf((target - _coins_shown) * 10.0, COIN_TICK_MIN) * delta
		_coins_shown = minf(target, _coins_shown + step)
	var coins_text := Loc.num(floorf(_coins_shown))
	if coins_text != _last_coins_text:
		_last_coins_text = coins_text
		_coins.text = coins_text
		writes += 1
	_sync_active(st)
	_sync_build(st)
	var wave_text: String = Loc.key("hud.wave.count", {"n": st.wave, "total": st.waves_total})
	if wave_text != _last_wave_text:
		_last_wave_text = wave_text
		_wave.text = wave_text
		writes += 1
	var hp_text: String = Loc.key("hud.castle.hp", {"n": Loc.num(st.base_hp), "max": Loc.num(st.base_max)})
	if hp_text != _last_hp_text:
		_last_hp_text = hp_text
		_hp.text = hp_text
		writes += 1
	var frac: float = 1.0 if st.base_max <= 0.0 else clampf(st.base_hp / st.base_max, 0.0, 1.0)
	if not is_equal_approx(frac, _last_hp_frac):
		_last_hp_frac = frac
		_hp_bar.value = frac
	# the two haptics the port plan names: the castle taking damage, and a boss going down
	if _last_base_hp >= 0.0 and st.base_hp < _last_base_hp - 0.001:
		_vibrate(false)
	if _last_bosses >= 0 and st.stats.bosses > _last_bosses:
		_vibrate(true)
	_last_base_hp = st.base_hp
	_last_bosses = st.stats.bosses


func _vibrate(heavy: bool) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	var st := _state()
	if sfx == null or st == null:
		return
	sfx.haptic(st.bal.haptic_ms_heavy if heavy else st.bal.haptic_ms_tap)


func _state() -> SimState:
	var game := get_node_or_null("/root/Game")
	return game.state if game != null else null


# --- intents ----------------------------------------------------------------------------

## The level 7 active (T9.1): one button, in the lower right, above the build button and
## clear of the touch stick's rest box. It is built for every run and shown only when the hero
## data asks for it and the hero is level 7, so a hero without an active gets no control.
func _build_active_button() -> void:
	_active = UiKit.button("hud.active", false, UiKit.SIZE_BODY)
	_active.name = "ActiveButton"
	_active.anchor_left = 1.0
	_active.anchor_top = 1.0
	_active.anchor_right = 1.0
	_active.anchor_bottom = 1.0
	_active.offset_left = -144.0
	_active.offset_top = -208.0
	_active.offset_right = -24.0
	_active.offset_bottom = -136.0
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		_active.remove_theme_stylebox_override(st)
	_active.theme_type_variation = &"BtnSecondary"
	_active.pressed.connect(_on_active_pressed)
	_active.visible = false
	_sweep = CooldownSweep.new()
	_sweep.name = "CooldownSweep"
	_active.add_child(_sweep)
	add_child(_active)


## The rectangle the active button occupies, in the HUD's own coordinates, for a viewport of
## `size`. The test holds it clear of the stick and of the build button.
static func active_rect(size: Vector2) -> Rect2:
	return Rect2(size.x - 132.0, size.y - 192.0, 108.0, 72.0)


func _on_active_pressed() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null or game.state == null:
		return
	if not PlayerSim.activate(game.state):
		return
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.haptic(game.state.bal.haptic_ms_tap)


func _on_build_pressed() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return
	if not game.build_nearest():
		return
	var st: SimState = game.state
	var sfx := get_node_or_null("/root/Sfx")
	if st != null and sfx != null:
		sfx.haptic(st.bal.haptic_ms_tap)


# --- run lifecycle ----------------------------------------------------------------------

func _on_run_started(st: SimState) -> void:
	# a fresh run means every cached value is wrong, including the ones the last run left
	_coins_shown = -1.0
	_last_coins_text = ""
	_last_wave_text = ""
	_last_hp_text = ""
	_last_hp_frac = -1.0
	_last_base_hp = -1.0
	_last_bosses = -1
	visible = true
	_sync(st)


func _on_run_ended(_outcome: StringName) -> void:
	visible = false


func _on_run_abandoned() -> void:
	visible = false


## Shows the active button when the run can use one, and puts the cooldown on its face. The
## button's visibility is the hero's data flag and the hero's level, read from the state, so no
## control is hardcoded to a hero id.
## The build button says what a press will do: ready (orange), cannot afford yet (grey, the
## price still short) or cooling down (grey, seconds left). Nothing here is invented: it reads
## the pads and the purse.
func _sync_build(st: SimState) -> void:
	if _build == null or st.player == null:
		return
	# an offer is owed and the sheet covers the bottom of the screen: the build button would be
	# drawn through it, and there is nothing to build while the run waits on the pick
	_build.visible = not st.offer_active
	var ready := false
	var short := INF
	var wait := INF
	for pad in st.pads:
		if not pad.active or pad.done:
			continue
		if pad.cool > 0.0:
			wait = minf(wait, pad.cool)
			continue
		var need: float = pad.cost - pad.paid - st.player.coins
		if need <= 0.0:
			ready = true
		else:
			short = minf(short, need)
	var key := "hud.build"
	var params := {}
	var variation := &"BtnPrimary"
	if not ready:
		variation = &"BtnLocked"
		if short < INF:
			key = "hud.build.need"
			params = {"n": Loc.num(ceilf(short))}
		elif wait < INF:
			key = "hud.build.wait"
			params = {"s": ceili(wait)}
	var text := Loc.key(key, params)
	if _build.text != text:
		_build.text = text
	if _build.theme_type_variation != variation:
		_build.theme_type_variation = variation
		if ready:
			_build.remove_theme_color_override("font_color")
		else:
			_build.add_theme_color_override("font_color", UiTokens.CREAM_DIM)


func _sync_active(st: SimState) -> void:
	if _active == null:
		return
	var show: bool = st.hero != null and st.hero.active_button and st.hero.active != null
	if show:
		show = st.hero.active.kind != HeroPerk.Kind.NONE and st.hero_level >= st.bal.hero_active_level
	if _active.visible != show:
		_active.visible = show
	if not show:
		return
	_sweep.set_fraction(st.player.active_cd / maxf(0.001, st.bal.active_cooldown))
	var cd: int = ceili(st.player.active_cd)
	if cd != _last_active_cd:
		_last_active_cd = cd
		_active.text = Loc.key("hud.active") if cd <= 0 else Loc.key("hud.active.cd", {"n": cd})
		_active.disabled = cd > 0
