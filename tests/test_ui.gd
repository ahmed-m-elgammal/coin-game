extends SceneTree
## Proves E6: the screens exist, every word on them is a translation key, the HUD writes only
## what changed, the card sheet offers a hand and takes the left card when it is ignored, a
## tap builds, the stick's base stays put, the safe area is applied, and a run can be started,
## lost, scored, chested and restarted without leaving the app.
##
##   godot --headless --script tests/test_ui.gd
##
## Two frames: the first builds every screen and applies a stand-in notch, the second runs the
## checks that need the layout the container deferred to the end of the frame.
##
## Nothing here needs a GPU. The pixels are in tools/ui_shot.gd.
##
## Exit: 0 pass, 1 failure.

const WORLD := preload("res://scenes/world.tscn")

var failures := 0
var checks := 0
var phase := 0

var world: Node = null
var safe: SafeArea = null
var hud: Hud = null
var stick: TouchStick = null
var tap: TapInput = null
var sheet: CardSheet = null
var title: TitleScreen = null
var run_end: RunEnd = null
var game: Node = null
var steer := PackedFloat64Array([0.0, 0.0])


func _initialize() -> void:
	UiState.reset()
	UiKit.reset_keys()
	game = get_root().get_node_or_null("Game")
	world = WORLD.instantiate()
	get_root().add_child(world)
	# the test drives the clock itself, so the engine's own tick cannot race the checks
	world.set_process(false)
	world.set_physics_process(false)
	safe = world.get_node("HUD/SafeArea") as SafeArea
	hud = world.get_node("HUD/SafeArea/Screen/Hud") as Hud
	stick = world.get_node("HUD/SafeArea/Screen/TouchStick") as TouchStick
	tap = world.get_node("HUD/SafeArea/Screen/TapInput") as TapInput
	sheet = world.get_node("HUD/SafeArea/Screen/CardSheet") as CardSheet
	title = world.get_node("HUD/SafeArea/Screen/Title") as TitleScreen
	run_end = world.get_node("HUD/SafeArea/Screen/RunEnd") as RunEnd


func _process(_delta: float) -> bool:
	phase += 1
	if phase == 1:
		_check_title()
		_check_start()
		_check_hud()
		_check_safe_insets()
		return false
	_check_safe_layout()
	_check_layout()
	_check_stick()
	_check_offer()
	_check_tap_build()
	_check_run_end()
	_check_keys()
	_finish()
	return true


# =====================================================================================
# T6.3: the front door
# =====================================================================================

func _check_title() -> void:
	_check(title.is_shown(), "the title screen is not up at boot")
	_check(game.state == null, "a run was started before the player pressed play")
	_check(UiState.modal_open, "the title screen does not hold the board still")
	var play := _by_name(title, "Play") as Button
	_check(play != null, "the title screen has no play button")
	_press(play)


func _check_start() -> void:
	_check(game.state != null, "pressing play did not start a run")
	_check(not title.is_shown(), "the title screen is still up after a run started")
	_check(not UiState.modal_open, "a screen is still blocking the board after the run started")
	_check(world.state == game.state, "the world did not attach the run the title screen started")
	_check(hud.visible, "the HUD is not visible during a run")
	_check(game.state.deck.size() > 0, "the run started with an empty deck, so no offer can exist")


# =====================================================================================
# T6.1: every word is a key, and the HUD writes only what changed
# =====================================================================================

func _check_hud() -> void:
	var st: SimState = game.state
	hud._sync(st)
	_check(hud.writes > 0, "the HUD wrote nothing on its first sync")
	var writes: int = hud.writes
	for i in range(10):
		hud._sync(st)
	_check(hud.writes == writes, "the HUD wrote %d labels for ten frames in which nothing changed" % (hud.writes - writes))
	# a gain ticks up over a few frames and then settles; a spend snaps on the spot
	var total: float = st.player.coins + 7.0
	st.player.coins = total
	hud._sync(st)
	_check(hud.writes > writes, "the HUD did not write for a coin change")
	_check(hud._coins.text != Loc.num(total), "the counter jumped to the truth instead of ticking to it")
	for i in range(90):
		hud._sync(st)
	_check(hud._coins.text == Loc.num(total), "the counter never reached the truth")
	writes = hud.writes
	for i in range(10):
		hud._sync(st)
	_check(hud.writes == writes, "the counter kept writing after it settled")
	st.player.coins = total - 5.0
	hud._sync(st)
	_check(hud._coins.text == Loc.num(total - 5.0), "a spend did not snap the counter down")
	var wave_text := Loc.key("hud.wave.count", {"n": st.wave, "total": st.waves_total})
	_check(_find_label(hud, wave_text) != null, "the wave label does not read as its key with the run's wave")
	_check(_by_name(hud, "BuildButton") != null, "the HUD has no build button")


# =====================================================================================
# T6.4: safe area, portrait, one thumb
# =====================================================================================

func _check_safe_insets() -> void:
	_check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 6, "the project is not locked to sensor landscape")
	_check(String(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items", "the project does not scale the UI with the device")
	_check(ViewportPolicy.design_for(Vector2(812.0, 375.0)) == ViewportPolicy.LANDSCAPE, "a landscape window does not use the landscape design size")
	_check(ViewportPolicy.design_for(Vector2(375.0, 812.0)) == ViewportPolicy.PORTRAIT, "a portrait window does not use the portrait design size")
	_check(ViewportPolicy.design_for(Vector2(1024.0, 768.0)) == ViewportPolicy.LANDSCAPE and ViewportPolicy.design_for(Vector2(768.0, 1024.0)) == ViewportPolicy.PORTRAIT, "a tablet does not follow its orientation")
	# an 812x375 phone: a 47 px notch on the left, 47 px on the right and a 21 px gesture bar
	safe.use_insets(Rect2i(47, 0, 812 - 94, 375 - 21), Vector2i(812, 375))
	var insets := safe.insets()
	var scale: float = safe.get_viewport_rect().size.x / 812.0
	var scale_y: float = safe.get_viewport_rect().size.y / 375.0
	_check(float(insets["left"]) >= 47.0 * scale - 1.0, "the left inset %d is under the 47 px notch" % int(insets["left"]))
	_check(float(insets["right"]) >= 47.0 * scale - 1.0, "the right inset %d is under the 47 px notch" % int(insets["right"]))
	_check(float(insets["bottom"]) >= 21.0 * scale_y - 1.0, "the bottom inset %d is under the gesture bar" % int(insets["bottom"]))
	_check(float(insets["top"]) >= SafeArea.MIN_MARGIN, "the top inset %d is under the floor" % int(insets["top"]))
	# the same phone upright puts the notch back on the top and bottom
	safe.use_insets(Rect2i(0, 47, 375, 812 - 47 - 34), Vector2i(375, 812))


func _check_safe_layout() -> void:
	var insets := safe.insets()
	var screen := world.get_node("HUD/SafeArea/Screen") as Control
	var rect: Rect2 = screen.get_rect()
	var view: Vector2 = safe.get_viewport_rect().size
	_check(is_equal_approx(rect.position.y, float(insets["top"])), "the screens start at %.1f, the safe area's top is %d" % [rect.position.y, int(insets["top"])])
	_check(is_equal_approx(rect.size.y, view.y - float(insets["top"]) - float(insets["bottom"])), "the screens are %.1f tall in a safe area of %.1f" % [rect.size.y, view.y - float(insets["top"]) - float(insets["bottom"])])
	_check(hud.global_position.y >= float(insets["top"]) - 1.0, "the HUD starts at %.1f, above the safe area" % hud.global_position.y)


func _check_layout() -> void:
	var screen := world.get_node("HUD/SafeArea/Screen") as Control
	var rect: Rect2 = screen.get_rect()
	var buttons := _all_buttons(screen)
	_check(buttons.size() >= 2, "only %d buttons are on screen" % buttons.size())
	var small: Array[String] = []
	for button in buttons:
		var size: Vector2 = (button as Control).size
		if size.x < 44.0 or size.y < 44.0:
			small.append("%s %.0fx%.0f" % [(button as Button).text, size.x, size.y])
	_check(small.is_empty(), "tap targets under 44 px: %s" % str(small))
	# the two controls a thumb uses while playing sit in the bottom half, one per side
	var build := _by_name(hud, "BuildButton") as Button
	var build_center: Vector2 = build.get_global_rect().get_center()
	_check(build_center.y > rect.size.y * 0.5, "the build button is not in the bottom half of the screen")
	var base := stick.base_position()
	_check(base.y > rect.size.y * 0.5, "the stick rests above the middle of the screen")
	_check(base.x < rect.size.x * 0.5, "the stick rests on the right half, where the build button is")
	_check(build_center.x > rect.size.x * 0.5, "the build button is not on the right half")


# =====================================================================================
# T6.5: the fixed base, the tap, the build button, the haptics
# =====================================================================================

func _check_stick() -> void:
	var rest := stick.base_position()
	stick._begin(0, Vector2(120.0, 300.0))
	stick._update(Vector2(220.0, 300.0))
	_check(stick.base_position() == rest, "the stick base moved under the thumb instead of staying put")
	_check(stick.dir.x > 0.5, "a drag to the right did not steer right")
	stick._end(Vector2(220.0, 300.0))
	_check(stick.dir == Vector2.ZERO, "releasing the stick left the hero walking")
	var taps := [0]
	stick.tapped.connect(func(_at: Vector2) -> void: taps[0] += 1)
	stick._begin(0, Vector2(150.0, 400.0))
	stick._end(Vector2(152.0, 401.0))
	_check(taps[0] == 1, "a press that lifted without moving did not read as a tap")
	stick._begin(0, Vector2(150.0, 400.0))
	stick._update(Vector2(240.0, 400.0))
	stick._end(Vector2(240.0, 400.0))
	_check(taps[0] == 1, "a drag was also reported as a tap")


func _check_tap_build() -> void:
	_ensure_run()
	var st: SimState = game.state
	_check(st != null and not st.over, "no live run to build in")
	if st == null or st.over:
		return
	# An offer pauses the run, so a walk started while one is open never happens. Resolve it
	# first, so the state this check starts from is known rather than left over from however
	# many frames the phases above consumed.
	_resolve_offer(st)
	var pad := _open_build_pad(st)
	_check(pad != null, "the run has no open build plot to tap")
	if pad == null:
		return
	st.player.coins = 500.0
	# Start the walk from just outside the plot. Where the hero happened to be standing when
	# this phase began depends on how many frames the phases above consumed, and from some
	# of those spots the straight-line walk to this plot never finishes. One and a half tiles
	# out still leaves the goal alone moving the hero, which is what the check is about.
	st.player.x = pad.x
	st.player.y = pad.y + 1.5
	st.player.goal_active = false
	var cam: Camera3D = world.rig.camera
	var screen_at: Vector2 = cam.unproject_position(Vector3(pad.x, 0.0, pad.y))
	var taps_before: int = tap.taps
	tap._on_tapped(screen_at)
	_check(tap.taps == taps_before + 1, "a tap on a plot was not acted on")
	_check(st.player.goal_active, "the tap did not send the hero to the plot")
	_check(is_equal_approx(st.player.goal_x, pad.x) and is_equal_approx(st.player.goal_y, pad.y), "the walk goal is not the plot's position")
	# The ground: a tap does nothing where the tap input itself finds no plot. 300 px to the
	# right was only ever clear of the plot the deck at the time happened to pick, so the
	# point is searched for against the run's pads instead of assumed.
	var ground: Variant = _ground_point(screen_at)
	_check(ground != null, "every point 300 px or more from the plot still reads as a plot")
	if ground != null:
		tap._on_tapped(ground)
		_check(tap.taps == taps_before + 1, "a tap on the ground was treated as a tap on a plot")
	# walk there with no stick input at all: the goal alone moves the hero, and standing pays
	# Walk with no stick input at all: the goal alone moves the hero, and standing pays. The
	# walk is stepped here rather than through `_step_quiet` because that helper returns the
	# moment an offer opens, which would cut the walk short and make this check depend on the
	# wave the run happened to be on. A build plot is the plot under test: paying it off sets
	# `done` for good, where a repeatable plot would zero `paid` and start a cooldown.
	var paid_before: float = pad.paid
	var arrived: bool = false
	for i in range(1800):
		_resolve_offer(st)
		game.step(Sim.step_dt(st), 0.0, 0.0)
		if not st.player.goal_active:
			arrived = true
			break
	_check(arrived, "the hero never arrived at plot %d (%s)" % [pad.id, pad.kind])
	for i in range(240):
		if pad.paid > paid_before or pad.done:
			break
		_resolve_offer(st)
		game.step(Sim.step_dt(st), 0.0, 0.0)
	_check(pad.paid > paid_before or pad.done,
		"arriving at plot %d (%s) did not start paying for it" % [pad.id, pad.kind])
	# the build button sends the same intent to the nearest plot it can pay for
	st.player.coins = 500.0
	st.player.goal_active = false
	var build := _by_name(hud, "BuildButton") as Button
	_press(build)
	_check(st.player.goal_active, "the build button did not send the hero anywhere")
	_check(st.bal.haptic_ms_tap == 30 and st.bal.haptic_ms_heavy == 60, "the haptic lengths are not the balance's 30 and 60 ms")


## Step with no input at all, so a walk goal is the only thing moving the hero.
func _step_quiet(steps: int) -> void:
	for i in range(steps):
		var st: SimState = game.state
		if st == null or st.over or st.offer_active:
			return
		game.step(Sim.step_dt(st), 0.0, 0.0)


## Step the run the way the bench does, minus the offer resolver, so an offer stays open for
## the sheet to show.
func _step_run(steps: int) -> void:
	for i in range(steps):
		var st: SimState = game.state
		if st == null or st.over or st.offer_active:
			return
		SimAutopilot.steer(st, steer)
		game.step(Sim.step_dt(st), steer[0], steer[1])
		if st.over or st.offer_active:
			return
		SimAutopilot.economy(st)


func _open_pad(st: SimState) -> SimState.PadState:
	for pad in st.pads:
		if pad.active and not pad.done:
			return pad
	return null


## The first open plot that builds a tower. A build plot finishes once, so `done` stays true
## and cannot be undone by a repeat the way a repeatable plot's `paid` can.
func _open_build_pad(st: SimState) -> SimState.PadState:
	for pad in st.pads:
		if pad.active and not pad.done and pad.kind == &"build":
			return pad
	return null


## A screen point that the tap input reads as empty ground: further than its magnet radius
## from every open plot. Searched outward from `from` rather than assuming a fixed offset.
func _ground_point(from: Vector2) -> Variant:
	for offset in [300.0, 360.0, 420.0, 480.0, -300.0, -360.0, -420.0, -480.0, 0.0]:
		var at: Vector2 = from + Vector2(offset, 240.0)
		if tap.nearest_pad(at) == null:
			return at
	return null


## Take the open offer, if there is one: a run with an offer up is paused by design, and the
## tap path is what this file is testing, not the sheet.
func _resolve_offer(st: SimState) -> void:
	if st != null and st.offer_active:
		Cards.pick(st, 0)


# =====================================================================================
# T6.2: the card sheet
# =====================================================================================

func _check_offer() -> void:
	_ensure_run()
	var opened := false
	for i in range(80):
		_step_run(400)
		if sheet.is_open():
			opened = true
			break
		if game.state == null or game.state.over:
			_ensure_run()
	_check(opened, "no card offer reached the sheet")
	if not opened:
		return
	var st: SimState = game.state
	_check(st.offer_active, "the sheet is up but the run is not paused on an offer")
	_check(sheet.cards.size() == st.bal.hand_size, "the sheet shows %d cards, the balance offers %d" % [sheet.cards.size(), st.bal.hand_size])
	_check(UiState.modal_open, "the card sheet does not hold the board still")
	# the fight stays visible: the sheet is a bottom sheet, not a full screen
	var panel := sheet.get_node("Sheet") as Control
	var covered: float = panel.get_global_rect().size.y / maxf(1.0, sheet.get_global_rect().size.y)
	_check(covered < 0.66, "the sheet covers %.0f%% of the screen, so the fight is not visible behind it" % (covered * 100.0))
	var row := _find_row(sheet)
	_check(row != null and row.get_child_count() == sheet.cards.size(), "the sheet did not build one tile per card")
	var colours: Array[Color] = []
	for i in range(sheet.cards.size()):
		var card := st.card_defs.get(sheet.cards[i]) as CardDef
		var tile := row.get_child(i) as Button
		var style := tile.get_theme_stylebox("normal") as StyleBoxFlat
		_check(style.border_color == UiKit.rarity_color(int(card.rarity)), "card %s is not framed in its rarity colour" % card.id)
		if not colours.has(style.border_color):
			colours.append(style.border_color)
		_check(_find_label(tile, Loc.key(card.name_key)) != null, "card %s has no name on its tile" % card.id)
		_check(_find_label(tile, Loc.key(card.desc_key)) != null, "card %s has no description on its tile" % card.id)
	# the reveal: the left card turns face up first, the right card is still mid flip, and
	# the whole hand settles at identity, which is the frame cost of a settled sheet
	sheet.tick(CardSheet.REVEAL_STAGGER + CardSheet.REVEAL_SECONDS)
	var left_tile := row.get_child(0) as Control
	var right_tile := row.get_child(row.get_child_count() - 1) as Control
	_check(left_tile.modulate.a >= 1.0 and left_tile.scale == Vector2.ONE, "the left card has not finished its flip when its turn is over")
	_check(right_tile.scale.x < 1.0 or right_tile.modulate.a < 1.0, "the right card flipped with the left one: there is no stagger")
	sheet.tick(1.0)
	var settled := true
	for t in row.get_children():
		var tile := t as Control
		if tile.modulate.a < 1.0 or tile.scale != Vector2.ONE:
			settled = false
	_check(settled, "a card never settled at identity after the reveal")
	# the reroll button quotes the price the simulation will charge
	var reroll := _by_name(sheet, "Reroll") as Button
	_check(reroll != null, "the sheet has no reroll button")
	var price: float = game.reroll_price()
	_check(reroll.text == Loc.key("card.sheet.reroll", {"n": Loc.num(price)}), "the reroll button says \"%s\", not the price %s" % [reroll.text, Loc.num(price)])
	st.player.coins = 500.0
	sheet._refresh_reroll(st)
	_check(not reroll.disabled, "the reroll button is disabled with 500 coins")
	var coins_before: float = st.player.coins
	_press(reroll)
	_check(st.offer_rerolls == 1, "pressing reroll did not reroll the offer")
	_check(is_equal_approx(st.player.coins, coins_before - price), "the reroll did not cost the price it quoted")
	_check(st.offer_active, "rerolling closed the offer")
	_check(sheet.cards.size() > 0, "rerolling left the sheet empty")
	# the pause menu with an offer up: the sheet steps aside, and the countdown stops with it
	var pause := world.get_node_or_null("HUD/SafeArea/Screen/Hud/PauseMenu") as PauseMenu
	_check(pause != null, "the world has no pause menu")
	if pause != null:
		# the number a player reads, not the variable behind it
		var shown_before: String = sheet._auto_label.text
		var left_before: float = sheet.remaining()
		pause.open()
		_check(not sheet.visible, "the sheet stayed on screen under the pause menu")
		# three seconds of frames with the menu up, through the same entry the engine uses
		for i in range(3):
			sheet._process(1.0)
		_check(sheet._auto_label.text == shown_before, "the countdown label moved behind the pause menu")
		_check(is_equal_approx(sheet.remaining(), left_before), "the countdown ran behind the pause menu")
		pause.resume()
		_check(sheet.visible, "the sheet did not come back when the player resumed")
		_check(sheet._auto_label.text == shown_before, "the label reads a different number after the pause")
		_check(is_equal_approx(sheet.remaining(), left_before), "the countdown moved while the menu was up")
		# a tenth of a second later the label still shows the same second: nothing was lost
		sheet.tick(0.1)
		_check(sheet._auto_label.text == shown_before, "the pause cost the player part of a second")
		_check(UiState.modal_open, "resuming left the offer with no modal flag")
	# ignore it: twelve seconds and the left card is taken
	var left: StringName = sheet.cards[0]
	var picks_before: int = int(st.card_picks.get(left, 0))
	var auto_before: int = sheet.auto_picks
	sheet.tick(st.bal.offer_auto_pick_seconds * 0.5)
	_check(sheet.auto_picks == auto_before, "the sheet auto-picked after half the countdown")
	sheet.tick(st.bal.offer_auto_pick_seconds)
	_check(sheet.auto_picks == auto_before + 1, "ignoring the sheet for the full countdown did not auto-pick")
	_check(not st.offer_active, "the auto pick left the run paused on an offer")
	_check(int(st.card_picks.get(left, 0)) == picks_before + 1, "the auto pick did not take the left card")
	_check(not sheet.is_open(), "the sheet stayed up after the auto pick")
	_check(not UiState.modal_open, "the board is still held after the sheet closed")
	# and taking one by hand takes that one
	var taken := false
	for i in range(60):
		_step_run(400)
		if sheet.is_open():
			taken = true
			break
		if game.state == null or game.state.over:
			_ensure_run()
	_check(taken, "a second offer never reached the sheet")
	if taken:
		var st2: SimState = game.state
		var row2 := _find_row(sheet)
		var middle: StringName = sheet.cards[1]
		var before: int = int(st2.card_picks.get(middle, 0))
		_press(row2.get_child(1) as Button)
		_check(int(st2.card_picks.get(middle, 0)) == before + 1, "pressing a card tile did not take that card")
		_check(not st2.offer_active, "taking a card left the run paused")


# =====================================================================================
# T6.3: the run end screen, the chest, the restart
# =====================================================================================

func _check_run_end() -> void:
	_ensure_run()
	var st: SimState = game.state
	_check(st != null and not st.over, "no live run to end")
	if st == null or st.over:
		return
	# one enemy at the wall with the castle on one point: the simulation's own loss condition
	if st.offer_active:
		sheet.tick(999.0)
	st.base_hp = 1.0
	st.base_max = 1.0
	var kinds: Array = st.enemy_defs.keys()
	kinds.sort()
	var e := st.acquire_enemy()
	e.id = SimState.take_id(st)
	e.kind = kinds[0] if not kinds.is_empty() else &""
	e.x = st.bal.base_x
	e.y = st.bal.base_y
	e.r = 0.3
	e.hp = 1.0
	e.max_hp = 1.0
	e.dmg = 99.0
	e.atk_rate = 1.0
	e.atk = 0.0
	st.enemies.append(e)
	game.step(Sim.step_dt(st), 0.0, 0.0)
	_check(st.over, "a run whose castle took a killing hit did not end")
	_check(run_end.visible, "the run end screen did not appear when the run ended")
	_check(not sheet.is_open(), "the card sheet is still up over the run end screen")
	_check(_find_label(run_end, Loc.key("run_end.loss.title")) != null, "the run end screen does not say the run was lost")
	_check(_find_label(run_end, Loc.key("run_end.waves", {"n": st.wave, "total": st.waves_total})) != null, "the run end screen does not report the wave the run reached")
	var chest := _by_name(run_end, "Chest") as Button
	_check(chest != null, "the run end screen has no chest")
	_press(chest)
	_check(run_end.chest_opened, "opening the chest did nothing")
	var payout: Profile.Payout = game.last_payout
	_check(payout != null, "the run was not banked when it ended")
	if payout != null:
		_check(_find_label(run_end, Loc.key("run_end.chest.gold", {"n": Loc.num(payout.gold)})) != null, "the opened chest does not show the banked gold")
	var old_run: StringName = st.run_id
	var old_tier: int = st.threat_tier
	var again := _by_name(run_end, "Again") as Button
	_check(again != null, "the run end screen cannot start another run")
	_press(again)
	_check(game.state != null and game.state != st, "play again did not start a fresh run")
	_check(game.state.run_id == old_run and game.state.threat_tier == old_tier, "play again started a different run or tier")
	_check(not run_end.visible, "the run end screen stayed up after a restart")
	_check(world.state == game.state, "the world did not draw the restarted run")
	_check(hud.visible, "the HUD is not back after a restart")
	# and back to the title, without leaving the app
	game.abandon_run()
	_check(title.is_shown(), "dropping a run did not show the title screen")
	# the board now draws the title's backdrop run, which is never the dropped one
	_check(world.state != st and (world.state == null or world.showcase), "the board still draws a run that was dropped")


# =====================================================================================
# every key the screens used is in the table
# =====================================================================================

func _check_keys() -> void:
	_check(UiKit.used_keys.size() >= 20, "only %d translation keys were used; the screens are missing words" % UiKit.used_keys.size())
	var missing: Array[String] = []
	for key in UiKit.used_keys:
		if Loc.key(key) == key:
			missing.append(key)
	_check(missing.is_empty(), "keys the screens use that data/i18n/strings.csv does not have: %s" % str(missing))
	var csv := FileAccess.open("res://data/i18n/strings.csv", FileAccess.READ)
	_check(csv != null, "data/i18n/strings.csv could not be opened")
	if csv != null:
		var langs: int = csv.get_csv_line().size()
		csv.close()
		_check(langs == 3, "strings.csv has %d columns, expected a key and two languages" % langs)


# =====================================================================================
# helpers
# =====================================================================================

## Start a run if none is live: through the title screen, the way a player would.
func _ensure_run() -> void:
	if game.state != null and not game.state.over:
		return
	title.show_screen()
	_press(_by_name(title, "Play") as Button)


func _press(button: Button) -> void:
	if button == null:
		return
	button.pressed.emit()


func _by_name(root: Node, name: String) -> Node:
	if root == null:
		return null
	return root.find_child(name, true, false)


func _find_row(root: Node) -> BoxContainer:
	for node in _walk(root):
		if node is BoxContainer and (node as BoxContainer).get_child_count() > 0:
			var first: Node = node.get_child(0)
			if first is Button and (first as Button).custom_minimum_size.y >= CardSheet.CARD_HEIGHT_LANDSCAPE:
				return node as BoxContainer
	return null


func _find_label(root: Node, text: String) -> Label:
	for node in _walk(root):
		if node is Label and (node as Label).text == text:
			return node as Label
	return null


func _all_buttons(root: Node) -> Array:
	var out: Array = []
	for node in _walk(root):
		if node is Button and (node as Button).is_visible_in_tree():
			out.append(node)
	return out


func _walk(root: Node) -> Array:
	var out: Array = [root]
	for child in root.get_children():
		out.append_array(_walk(child))
	return out


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	print("FAIL: %s" % message)


func _finish() -> void:
	print("test_ui: %d checks, %d failures" % [checks, failures])
	print("test_ui: %s" % ("RESULT: PASS" if failures == 0 else "RESULT: FAIL"))
	quit(0 if failures == 0 else 1)
