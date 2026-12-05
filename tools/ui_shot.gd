extends SceneTree
## Renders every E6 screen and saves one PNG per screen, for the screenshots T6.1 to T6.5 are
## judged on. The run is a real run: the title screen's own Play button starts it, the bench
## autopilot plays it, and the sheet is captured because the simulation is made to owe an offer.
##
##   xvfb-run -a -s "-screen 0 812x375x24" godot --rendering-driver opengl3 \
##       --resolution 812x375 --script tools/ui_shot.gd -- --prefix /tmp/e6/phone
##
## Flags after `--`:
##   --prefix PATH   where the PNGs go; each screen is written as PATH-<screen>.png
##                   (default /tmp/ui). Screens: title, settings, hud, sheet, end,
##                   end-chest.
##   --seed N        the run's seed (default 2026)
##   --wave N        play to this wave before the HUD shot (default 3)
##   --settle S      after reaching the wave, play S more seconds so the field is populated
##                   before the HUD shot (default 0: the shot lands at the spawn edge)
##   --hero ID       put this hero on the run (default the start hero), and
##   --level N       set its level, so the HUD shot shows the level 7 active button
##   --notch L,R,B   (omit it and the notch follows the window: landscape 44,44,21, portrait
##                   44 on top and 34 below) stand in for a display safe area on a phone held sideways: L pixels
##                   on the left, R on the right and B at the bottom (812x375 is an iPhone X
##                   in landscape: 44, 44 and 21), so the shots show the game where the
##                   notch and the gesture bar are, not on a desk
##
## Exit: 0 every screen captured, 2 a screen could not be captured.

const WORLD := "res://scenes/world.tscn"
const SCREEN := "HUD/SafeArea/Screen/"

var _prefix := "/tmp/ui"
var _seed := 2026
var _wave := 3
var _settle := 0.0
var _hero := &""
var _level := 1
var _notch_left := 0
var _notch_right := 0
var _notch_bottom := 0
var _notch_top := 0
var _notch_given := false
var _world: Node = null
var _stick: Node = null
var _failed := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var arg := args[i]
		var value := ""
		if arg.contains("="):
			value = arg.split("=", true, 1)[1]
			arg = arg.split("=", true, 1)[0]
		elif i + 1 < args.size() and not args[i + 1].begins_with("--"):
			value = args[i + 1]
			i += 1
		match arg:
			"--prefix":
				_prefix = value
			"--seed":
				_seed = int(value)
			"--wave":
				_wave = int(value)
			"--settle":
				_settle = float(value)
			"--hero":
				_hero = StringName(value)
			"--level":
				_level = int(value)
			"--notch":
				_notch_given = true
				var parts := value.split(",", false)
				_notch_left = int(parts[0])
				_notch_right = int(parts[1]) if parts.size() > 1 else 0
				_notch_bottom = int(parts[2]) if parts.size() > 2 else 0
		i += 1
	var packed := load(WORLD) as PackedScene
	_world = packed.instantiate()
	_world.autostart = false
	_world.autopilot = false
	_world.show_debug = false
	get_root().add_child(_world)
	_stick = _screen("TouchStick")
	# a watchdog: an error inside the coroutine would otherwise leave the loop running forever
	var watchdog := create_timer(240.0)
	watchdog.timeout.connect(_on_watchdog)
	_run()


# --- the run of screens ---------------------------------------------------------------

func _run() -> void:
	await _frames(2)
	# the root window only has a size once the loop has started
	var size := get_root().size
	if not _notch_given:
		# a phone's notch and gesture bar, stood in for from the window's shape: on its side
		# (wider than tall) the notch is on the left and right, upright it is on top
		if size.x > size.y:
			_notch_left = 44
			_notch_right = 44
			_notch_bottom = 21
		else:
			_notch_top = 44
			_notch_bottom = 34
	if _notch_left > 0 or _notch_right > 0 or _notch_bottom > 0 or _notch_top > 0:
		var safe := Rect2i(_notch_left, _notch_top, size.x - _notch_left - _notch_right, size.y - _notch_top - _notch_bottom)
		_world.get_node("HUD/SafeArea").use_insets(safe, size)
	await _frames(6)
	await _shot("title")

	# the settings screen, opened by the title screen's own button (T7.3)
	var gear := _screen("Title").find_child("Settings", true, false) as Button
	if gear == null:
		_fail("the title screen has no settings button")
		return
	gear.pressed.emit()
	await _frames(6)
	await _shot("settings")
	var back := _screen("Settings").find_child("Back", true, false) as Button
	if back == null:
		_fail("the settings screen has no back button")
		return
	back.pressed.emit()
	await _frames(6)

	# a run started: the Play button on the title screen, pressed the way a thumb presses it
	var play := _screen("Title").find_child("Play", true, false) as Button
	if play == null:
		_fail("the title screen has no Play button")
		return
	# the hero is chosen before the run starts, so the view builds the hero's own scene
	var game_pre: Node = get_root().get_node_or_null("/root/Game")
	if game_pre != null and (_hero != &"" or _level > 1):
		game_pre.next_hero = _hero
		game_pre.next_hero_level = _level
	play.pressed.emit()
	await _frames(6)
	var game: Node = get_root().get_node_or_null("/root/Game")
	if game == null or game.state == null:
		_fail("pressing Play did not start a run")
		return
	var st: SimState = game.state
	if _level > 1 or _hero != &"":
		# a run that started before the flags were known still gets the hero asked for
		Sim.set_hero(st, _hero, _level)
	print("ui_shot: run %s started, seed %d, %d cards in the deck" % [st.run_id, st.seed_value, st.deck.size()])

	# play forward until the wave asked for is on the board, taking any cards on the way
	var dt: float = Sim.step_dt(st)
	var steer := PackedFloat64Array([0.0, 0.0])
	var steps := 0
	while steps < 4000 and not st.over:
		if st.wave >= _wave and st.enemies.size() > 0 and not st.offer_active:
			break
		if st.offer_active:
			game.pick_card(0)
			continue
		SimAutopilot.steer(st, steer)
		game.step(dt, steer[0], steer[1])
		SimAutopilot.economy(st)
		steps += 1
	if st.over:
		_fail("the autopilot lost the run before wave %d" % _wave)
		return
	# enemies spawn at the board edge, so a shot taken the instant the wave starts shows an empty
	# field: --settle plays on so the wave has walked in before the HUD shot
	if _settle > 0.0:
		var settle_steps := int(_settle / dt)
		var settle_guard := 0
		while settle_guard < settle_steps and not st.over:
			if st.offer_active:
				game.pick_card(0)
				continue
			SimAutopilot.steer(st, steer)
			game.step(dt, steer[0], steer[1])
			SimAutopilot.economy(st)
			settle_guard += 1
	await _frames(8)

	# a thumb on the stick: it lands away from the base and the base stays where it is
	var base: Vector2 = _stick.base_position()
	var thumb := base + Vector2(128.0, -72.0)
	_stick._begin(0, base + Vector2(96.0, -54.0))
	await _frames(2)
	base = _stick.base_position()
	thumb = base + Vector2(128.0, -72.0)
	_stick._update(thumb)
	await _frames(24)
	await _shot("hud")
	_stick._end(thumb)
	await _frames(4)

	# the pause menu, then its quit confirm, then back to the run
	var pause := _screen("Hud").find_child("PauseMenu", true, false) as PauseMenu
	if pause == null:
		_fail("the HUD has no pause menu")
		return
	pause.open()
	await _frames(24)
	await _shot("pause")
	(pause.find_child("Quit", true, false) as Button).pressed.emit()
	await _frames(24)
	await _shot("pause-quit")
	pause.resume()
	await _frames(4)

	# the sheet: a hand out of the run's own generator, opened the way ?offer=1 opens one at run
	# start. The capture wants a sheet at the wave the run has reached, not at whichever wave
	# happens to owe an offer, so it does not play on and wait: moving the first offer from wave
	# 3 to wave 2 moved the shot, and a run that ended early took the shot with it.
	if not st.offer_active and not game.open_debug_offer(st):
		_fail("the run opened no card hand for the sheet shot (wave %d, offer %s)" % [st.wave, st.offer_active])
		return
	await _frames(30)
	await _shot("sheet")
	# the pause menu with an offer pending: the sheet steps aside and comes back on resume
	var cs := _screen("CardSheet")
	var shown: String = cs._auto_label.text
	pause.open()
	await _frames(24)
	await _shot("pause-offer")
	pause.resume()
	if cs._auto_label.text != shown:
		_fail("the offer countdown moved across the pause: %s before, %s after" % [shown, cs._auto_label.text])
	# the first frame after resume: the countdown is live again, so a shot taken seconds later
	# would show a smaller number and look like the pause had cost the player time
	await _frames(1)
	await _shot("sheet-resumed")

	# a card taken, then the loss: one enemy at the wall with the castle on one point
	game.pick_card(0)
	await _frames(6)
	_force_loss(st, game)
	# step the sim directly until the enemy lands: a render frame count is not a sim tick count
	var guard := 0
	while not st.over and guard < 1200:
		game.step(dt, 0.0, 0.0)
		guard += 1
	await _frames(10)
	if not st.over:
		_fail("the forced loss did not end the run (wave %d, enemies %d, base %.1f, offer %s)" % [st.wave, st.enemies.size(), st.base_hp, st.offer_active])
		return
	await _shot("end")

	var chest := _screen("RunEnd").find_child("Chest", true, false) as Button
	if chest == null:
		_fail("the run end screen has no chest")
		return
	chest.pressed.emit()
	await _frames(14)
	await _shot("end-chest")
	# no level up affordable: the Upgrade button is gone, not disabled
	var services := root.get_node_or_null("Services")
	if services != null and services.profile != null:
		services.profile.gold = 0
		_screen("RunEnd").refresh_upgrade()
		await _frames(8)
		await _shot("end-noup")

	print("ui_shot: wave %d, %d enemies, %d buildings, %d cards taken" % [
		st.wave, st.enemies.size(), st.buildings.size(), st.stats.cards_taken,
	])
	quit(2 if _failed else 0)


func _force_loss(st: SimState, game: Node) -> void:
	if st.offer_active:
		game.pick_card(0)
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
	# towers shoot a 1 hp enemy before it lands, depending on the card taken: the shot must
	# not depend on the seed, so this one cannot die
	e.hp = 1.0e9
	e.max_hp = 1.0e9
	e.dmg = 99.0
	e.atk_rate = 1.0
	e.atk = 0.0
	st.enemies.append(e)
	game.step(Sim.step_dt(st), 0.0, 0.0)


# --- plumbing ---------------------------------------------------------------------------

func _on_watchdog() -> void:
	_fail("timed out")


func _screen(name: String) -> Node:
	return _world.get_node(SCREEN + name)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var path := "%s-%s.png" % [_prefix, name]
	var err := img.save_png(path)
	if err != OK:
		_fail("could not write %s (error %d)" % [path, err])
		return
	print("ui_shot: %s %dx%d" % [path, img.get_width(), img.get_height()])


func _fail(message: String) -> void:
	printerr("ui_shot: %s" % message)
	_failed = true
	quit(2)
