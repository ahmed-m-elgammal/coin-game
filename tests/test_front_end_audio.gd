extends SceneTree
## Proves the front end's sound: the lobby has a bed from the first frame, and every button
## in the tree sounds its press wherever it was built and whoever built it.
##
##   godot --headless --path . --script tests/test_front_end_audio.gd
##
## Nothing here needs a speaker: a sound that played is a sound id in the map's play log, and
## the pool, the bus and the context are all state the audio server exposes.
##
## Exit: 0 pass, 1 failure.

const MAP_PATH := "res://data/audio/sfx_map.tres"
const Waves = preload("res://sim/waves.gd")
const PlayerSim = preload("res://sim/player_sim.gd")

var failures := 0
var checks := 0
var phase := 0
var sfx: Node = null
var map: AudioDef = null
var started := false


func _process(_delta: float) -> bool:
	phase += 1
	if phase < 2:
		# the autoloads run `_ready` on the first frame, so the bed is only playing from here
		return false
	if not started:
		started = true
		# the run-end check waits out a stinger, so the suite is a coroutine from here
		_run()
	return false


func _run() -> void:
	var reg := DataRegistry.load_all("res://data")
	_check(reg.problems.is_empty(), "the data set does not validate: %s" % str(reg.problems))
	if not reg.problems.is_empty():
		_finish()
		return
	map = load(MAP_PATH) as AudioDef
	_check(map != null, "there is no audio map at %s" % MAP_PATH)
	sfx = get_root().get_node_or_null("Sfx")
	_check(sfx != null, "there is no Sfx autoload")
	if map == null or sfx == null:
		_finish()
		return
	sfx.use_map(map)
	_check_lobby_bed()
	_check_button_press()
	_check_button_rehook()
	_check_muted_press()
	_check_variation()
	_check_chest()
	_check_active()
	_check_run_ending()
	_check_full_pool()
	_finish()


# --- the lobby -------------------------------------------------------------------------

## The front door has music before anything is pressed, and it is the lobby bed.
func _check_lobby_bed() -> void:
	_check(sfx.music_context() == &"menu", "the game opened on %s, not the lobby" % sfx.music_context())
	var music: AudioStreamPlayer = sfx.get_node_or_null("Music")
	_check(music != null, "there is no music player")
	if music == null:
		return
	_check(music.playing, "the lobby bed is not playing")
	var track: Dictionary = map.track(&"menu")
	_check(String(track.get("file", "")) == "res://assets/audio/music/music_menu.ogg",
		"the lobby context plays %s, not the bed" % track.get("file", "nothing"))
	_check(music.stream != null and music.stream is AudioStreamOggVorbis, "the bed is not an Ogg stream")
	_check(music.bus == &"Music", "the bed is on %s, not the Music bus" % music.bus)


# --- every button ----------------------------------------------------------------------

## A button built after the audio layer booted, inside a container that is added in one go.
func _check_button_press() -> void:
	var presses: int = sfx.presses
	var parent := Control.new()
	var button := Button.new()
	button.name = "AnyButton"
	parent.add_child(button)
	get_root().add_child(parent)
	_check(button.has_meta(sfx.PRESS_HOOK), "a button added to the tree was not hooked")
	OS.delay_msec(80)
	button.pressed.emit()
	_check(sfx.presses == presses + 1, "a button press did not sound (%d, was %d)" % [sfx.presses, presses])
	_check(sfx._last_ms.has(map.ui_press), "the press did not play the map's ui_press cue")
	parent.queue_free()


## A button that leaves the tree and comes back sounds one press, not two.
func _check_button_rehook() -> void:
	var button := Button.new()
	button.name = "TwiceButton"
	get_root().add_child(button)
	button.reparent(get_root())
	var presses: int = sfx.presses
	OS.delay_msec(80)
	button.pressed.emit()
	_check(sfx.presses == presses + 1,
		"a re-added button sounded %d presses, not 1" % (sfx.presses - presses))
	button.queue_free()


## Mute means mute: the switch is a promise about what the device does.
func _check_muted_press() -> void:
	var button := Button.new()
	button.name = "MutedButton"
	get_root().add_child(button)
	sfx.set_muted(true)
	var presses: int = sfx.presses
	OS.delay_msec(80)
	button.pressed.emit()
	_check(sfx.presses == presses, "a muted game still sounded a button press")
	sfx.set_muted(false)
	button.queue_free()


# --- the chest -------------------------------------------------------------------------

## The chest is the one press on a screen that is not a tap. It is named in the map, so the
## sound belongs to the moment rather than to `ui/run_end.gd`; a rebuild that renames the
## button falls back to the tap instead of going silent.
func _check_chest() -> void:
	_wait_for_voices(0)
	_check(map.cue_for_button(&"Chest") == &"chest_open",
		"the chest button plays %s" % map.cue_for_button(&"Chest"))
	_check(map.cue_for_button(&"Play") == map.ui_press, "a plain button does not play the tap")
	var chest := Button.new()
	chest.name = "Chest"
	get_root().add_child(chest)
	var presses: int = sfx.presses
	OS.delay_msec(80)
	chest.pressed.emit()
	_check(sfx.presses == presses + 1, "the chest button made no sound")
	_check(sfx._last_ms.has(&"chest_open"), "the chest played %s, not chest_open" % [sfx._last_ms.keys()])
	chest.queue_free()


# --- the level 7 active ------------------------------------------------------------------

## Every hero's level 7 active has a sound, and firing one puts it in the run's events. The
## check fires a real active on a real run state for every hero in the data set, so a hero
## added later without a cue fails here rather than going quiet in a match.
func _check_active() -> void:
	var reg := DataRegistry.load_all("res://data")
	_check(reg.heroes.size() >= 7, "the registry has %d heroes" % reg.heroes.size())
	var played := 0
	for hero_id in reg.heroes:
		var hero = reg.heroes[hero_id]
		var perk: HeroPerk = hero.active
		if perk == null:
			continue
		if hero.active_button:
			_check(perk.sfx != &"", "hero %s's active has no cue" % hero_id)
		if perk.sfx == &"":
			continue
		_check(map.cues.has(perk.sfx), "hero %s's active plays %s, which is not a cue" % [hero_id, perk.sfx])
		if not hero.active_button:
			# five heroes have no press at level 7 yet; their cue is checked, not fired
			continue
		var st: SimState = Sim.create(7, 0, [], null, &"normal", &"threat", reg, {}, hero_id, 7)
		_check(st.hero_level >= st.bal.hero_active_level, "hero %s starts below its active level" % hero_id)
		st.player.active_cd = 0.0
		# Three enemies in reach, so the actives that need a target (the falcon's mark, the
		# banner's raise, the potion, the ranger's volley) have one and can actually fire. They
		# stand inside the hero's own bow reach: the volley fires at what the bow could hit, so a
		# target at the map's edge would leave it with nothing to shoot.
		for i in 3:
			var e: SimState.EnemyState = Waves.spawn_enemy(st, &"warrior")
			e.x = st.player.x + 1.5 + 1.0 * float(i)
			e.y = st.player.y
			st.enemies.append(e)
		st.events.clear()
		_check(PlayerSim.activate(st), "hero %s's active did not fire" % hero_id)
		var fired := false
		for event in st.events:
			if event is Dictionary and String(event.get("type", "")) == "sfx" and StringName(event.get("name", &"")) == perk.sfx:
				fired = true
		_check(fired, "hero %s's active made no sound" % hero_id)
		played += 1
	_check(played >= 2, "%d heroes sounded their active" % played)
	var pressable := 0
	for hero_id in reg.heroes:
		var hero = reg.heroes[hero_id]
		if hero.active_button and hero.active != null and hero.active.sfx != &"":
			pressable += 1
	_check(played == pressable, "%d of %d heroes with a press sounded their active" % [played, pressable])


# --- the end of a run ------------------------------------------------------------------

## The run ends, the stinger gets the room, and the lobby bed comes back after it. The check
## drives a real loss - the castle's health at zero, one step of the run - so the signal, the
## simulation's own event and the music are all on their real paths.
func _check_run_ending() -> void:
	var game := get_root().get_node_or_null("Game")
	_check(game != null, "there is no Game autoload")
	if game == null:
		return
	_check(map.outcome_cue(&"win") == &"run_win", "a win plays %s" % map.outcome_cue(&"win"))
	_check(map.outcome_cue(&"loss") == &"run_lose", "a loss plays %s" % map.outcome_cue(&"loss"))
	_wait_for_voices(0)
	game.start_run(&"threat", 0, 2026)
	_check(sfx.music_context() == &"run", "a run did not start the run track")
	if game.state.offer_active:
		game.pick_card(0)
	# the castle falls the way it does in a real run: something is at the wall and swings
	var st: SimState = game.state
	st.spawn_left = 0
	st.enemies.clear()
	var foe: SimState.EnemyState = Waves.spawn_enemy(st)
	foe.x = st.bal.base_x + st.bal.castle_half + foe.r
	foe.y = st.bal.base_y
	foe.dmg = st.base_hp * 2.0
	game.step(2.0, 0.0, 0.0)
	_check(game.state.over, "the run did not end when the castle fell (offer=%s hp=%s dmg=%s)" % [game.state.offer_active, game.state.base_hp, foe.dmg])
	_check(sfx.music_context() == &"", "the music did not stop for the stinger: %s" % sfx.music_context())
	_check(sfx._last_ms.has(&"run_lose"), "the loss made no sound")
	var length: float = sfx._stream_length(&"run_lose")
	_check(length > 0.0, "the loss stinger has no length")
	# the bed comes back once the stinger has finished
	await create_timer(length + 0.4).timeout
	_check(sfx.music_context() == &"menu", "the lobby bed did not come back: %s" % sfx.music_context())
	var music: AudioStreamPlayer = sfx.get_node_or_null("Music")
	_check(music != null and music.playing, "the bed is not playing after the run")
	game.abandon_run()


# --- a full pool -----------------------------------------------------------------------

## The card sheet opens in the middle of a wave, which is exactly when every voice is busy. The
## hand's two sounds are priority rows, so they are heard anyway; an ordinary sound is still
## refused, so the pool stays a budget.
func _check_full_pool() -> void:
	_fill_pool()
	_check(sfx.active_voices() == sfx.voice_limit(),
		"the pool did not fill: %d of %d" % [sfx.active_voices(), sfx.voice_limit()])
	var plain := &""
	for id in map.cues:
		if not bool(map.cues[id].get("priority", false)) and float(map.cues[id].get("gap", 0.0)) <= 0.0:
			plain = id
			break
	_check(plain != &"", "every cue is a priority cue, so the pool is not a budget")
	if plain != &"":
		_check(not sfx.play(plain, NAN, NAN), "an ordinary sound played into a full pool")
	_check(bool(map.cue(&"card_offer").get("priority", false)), "the card offer is not a priority cue")
	_check(bool(map.cue(&"card_pick").get("priority", false)), "the card pick is not a priority cue")
	_check(sfx.play(&"card_offer", NAN, NAN), "the card offer was swallowed by a full pool")
	_check(sfx.play(&"card_pick", NAN, NAN), "the card pick was swallowed by a full pool")
	_check(sfx.active_voices() == sfx.voice_limit(),
		"a priority cue changed the voice count: %d" % sfx.active_voices())


## Every voice busy: one play of every cue in the map, in map order, until the pool is full.
func _fill_pool() -> void:
	for id in map.cues:
		if sfx.active_voices() >= sfx.voice_limit():
			return
		sfx.play(id, NAN, NAN)


# --- the coin, twelve times ------------------------------------------------------------

## A coin run is the same sample over and over. It may not be the same sample over and over:
## the map gives every cue a little pitch and level spread, and the coin more than the rest.
func _check_variation() -> void:
	_wait_for_voices(0)
	_check(map.pitch_variation > 0.0, "the map has no pitch variation, so every coin is identical")
	var spread: float = float(map.cue(&"coin").get("pitch", map.pitch_variation))
	_check(spread > 0.0, "the coin has no pitch spread")
	var low: float = pow(2.0, -spread / 12.0)
	var high: float = pow(2.0, spread / 12.0)
	var seen := {}
	for i in range(8):
		OS.delay_msec(80)
		if not sfx.play(&"coin", NAN, NAN):
			continue
		seen[snappedf(sfx.last_pitch, 0.0001)] = true
		_check(sfx.last_pitch >= low - 0.0001 and sfx.last_pitch <= high + 0.0001,
			"a coin played at %.3f, outside the map's %.3f to %.3f" % [sfx.last_pitch, low, high])
	_check(seen.size() >= 3, "eight coins used %d pitches, so the variation is not varying" % seen.size())
	# a stinger is a musical event: it is played at its own pitch or not at all
	OS.delay_msec(80)
	sfx.play(&"run_win", NAN, NAN)
	_check(absf(sfx.last_pitch - 1.0) < 0.0001,
		"the run's last sound was detuned to %.3f" % sfx.last_pitch)


# --- helpers ---------------------------------------------------------------------------

## Wait until at most `limit` voices are sounding, so a check that needs a free voice gets one
## without guessing how long the previous check's sounds are.
func _wait_for_voices(limit: int, timeout_ms: int = 3000) -> void:
	var waited := 0
	while sfx.active_voices() > limit and waited < timeout_ms:
		OS.delay_msec(50)
		waited += 50

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("test_front_end_audio: FAIL %s" % message)


func _finish() -> void:
	if failures == 0:
		print("test_front_end_audio: %d checks, 0 failures" % checks)
		print("test_front_end_audio: RESULT: PASS")
	else:
		print("test_front_end_audio: %d checks, %d failures" % [checks, failures])
		print("test_front_end_audio: RESULT: FAIL")
	quit(1 if failures > 0 else 0)
