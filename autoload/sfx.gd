## Sfx: the audio pool and the map from a game event to a sound.
##
## The simulation emits events and this node decides what they sound like, so no sound
## choice lives in sim/. Buses, the voice pool and the per-sound minimum gap are here
## (T7.2); the choices themselves are data, in `data/audio/sfx_map.tres` (`AudioDef`), so a
## sound is tuned by editing that file and a new one needs no code.
##
## Three buses, in the prototype's shape: `Sfx` and `Music` under `Master`, with `Master`
## carrying the prototype's compressor so sixty deaths at once cannot clip. The levels are
## the prototype's (`AudioDef.master_gain`, `sfx_gain`, `music_gain`), which is what "the
## mixer levels match the prototype" means in T7.2.
##
## Haptics live here for the same reason the sounds do: they are device output a screen asks
## for, never a rule. The lengths are data (`Balance.haptic_ms_tap`, `haptic_ms_heavy`).
##
## The two switches the HUD owns (mute and music) and the settings screen's battery saver are
## pushed in by `Services`, which owns the save (T7.3); this node only holds the state the
## mixer reads, so a button is never lying about what it does.
##
## The front end's sounds live here too: the lobby bed, a press for every button, and the
## moments a screen has but the simulation does not (the chest, the run's last stinger, the
## level 7 active). They hook the scene tree and the `Game` signals, never a screen: the audio
## layer listens for a `BaseButton` entering the tree and for `Game.run_ended`, so a screen can
## be rebuilt, renamed or replaced and still make its sounds. What each of those moments sounds
## like is data in the same map as everything else.
extends Node

## Emitted when either switch changes, so a button can redraw without polling.
signal settings_changed

const SFX_BUS := &"Sfx"
const MUSIC_BUS := &"Music"
## A muted bus is turned all the way down rather than stopped, so a sound already playing
## fades out instead of being cut.
const SILENT_DB := -80.0
## Set on a button this node has already hooked, so a button that leaves the tree and comes
## back does not sound its press twice.
const PRESS_HOOK := &"sfx_press_hooked"

## Every sound off. Music is a separate switch, as it is on every phone game.
var muted: bool = false
## Music on or off, independent of the effects.
var music_on: bool = true
## Haptics on or off. Off on the web and on desktop, where there is no motor to turn.
var haptics_on: bool = true
## Battery saver: fewer frames, and the music stops, which is where a phone run spends its
## battery. The setting itself is `Services.settings`.
var battery_saver: bool = false
## How many button presses this node has sounded. A test reads it.
var presses: int = 0
## The pitch ratio the last play used. A test reads it, because the variation is the one thing
## about a sound that is not in the file.
var last_pitch: float = 1.0

## The audio map (T7.2). Loaded from the registry at boot; a test can inject one.
var map: AudioDef = null

var _voices: Array[AudioStreamPlayer3D] = []
var _music: AudioStreamPlayer = null
var _streams: Dictionary = {}
var _last_ms: Dictionary = {}
var _music_context: StringName = &""
var _bus_ready: bool = false
## Per-play pitch and level variation. One generator with a fixed seed, so a session sounds
## the same twice and a bug report can be replayed; the variation is the same sound played
## slightly differently, not a random event in the game.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 2026
	map = _map_from_data()
	_setup_buses()
	_build_pool()
	_build_music()
	_apply_levels()
	_hook_buttons()
	# the game opens on the lobby, so the lobby has a bed from the first frame. `play_music`
	# is a no-op when that context is already playing, so a screen that re-shows itself never
	# restarts it.
	play_music(&"menu")
	# T7.4: a web build opened with ?latency=1 measures its own audio path and reports it, so
	# the number comes from the shipped build on the device, not from a desk
	if _latency_requested():
		await get_tree().process_frame
		await get_tree().process_frame
		AudioLatency.report()
	var game := get_node_or_null("/root/Game")
	if game != null:
		if game.has_signal("run_started"):
			game.run_started.connect(_on_run_started)
		if game.has_signal("run_ended"):
			game.run_ended.connect(_on_run_ended)
		if game.has_signal("run_abandoned"):
			game.run_abandoned.connect(_on_run_abandoned)


## True when the page was opened for a latency measurement (web only).
func _latency_requested() -> bool:
	if not OS.has_feature("web"):
		return false
	return String(JavaScriptBridge.eval("location.search", true)).contains("latency")


# --- the map ---------------------------------------------------------------------------

## The one audio resource the registry published, or null before the data set is loaded.
func _map_from_data() -> AudioDef:
	var data := get_node_or_null("/root/Data")
	if data == null:
		return null
	var audio: Dictionary = data.get("audio")
	if audio == null or audio.is_empty():
		return null
	var ids: Array = audio.keys()
	ids.sort()
	return audio[ids[0]] as AudioDef


## Adopt a map (a test, or a reload). Builds the pool again if the voice count changed.
func use_map(audio: AudioDef) -> void:
	map = audio
	_build_pool()
	_apply_levels()


func is_ready_to_play() -> bool:
	return map != null and not _voices.is_empty()


# --- buses -----------------------------------------------------------------------------

func _setup_buses() -> void:
	_ensure_bus(SFX_BUS)
	_ensure_bus(MUSIC_BUS)
	var master := AudioServer.get_bus_index("Master")
	if master >= 0 and not _has_effect(master, "AudioEffectCompressor"):
		# the prototype's final compressor: threshold -14 dB, ratio 6 (audio.ts init)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 6.0
		AudioServer.add_bus_effect(master, comp)
		var limit := AudioEffectLimiter.new()
		limit.ceiling_db = -0.5
		AudioServer.add_bus_effect(master, limit)
	_bus_ready = true


func _ensure_bus(bus_name: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, &"Master")
	return idx


func _has_effect(bus_index: int, class_name_want: String) -> bool:
	for i in range(AudioServer.get_bus_effect_count(bus_index)):
		var effect := AudioServer.get_bus_effect(bus_index, i)
		if effect != null and effect.get_class() == class_name_want:
			return true
	return false


## The prototype's levels, as bus gains: the effects at `master_gain * sfx_gain`, the music
## at `master_gain * music_gain`, and mute on top of both.
func _apply_levels() -> void:
	if not _bus_ready:
		return
	var sfx_idx := AudioServer.get_bus_index(SFX_BUS)
	var music_idx := AudioServer.get_bus_index(MUSIC_BUS)
	var master_gain: float = map.master_gain if map != null else 0.5
	var sfx_gain: float = map.sfx_gain if map != null else 1.0
	var music_gain: float = map.music_gain if map != null else 0.42
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(master_gain * sfx_gain))
		AudioServer.set_bus_mute(sfx_idx, muted)
	if music_idx >= 0:
		AudioServer.set_bus_volume_db(music_idx, linear_to_db(master_gain * music_gain))
		AudioServer.set_bus_mute(music_idx, muted or not music_on or battery_saver)


# --- the voice pool --------------------------------------------------------------------

func _build_pool() -> void:
	var want: int = map.max_voices if map != null else 14
	while _voices.size() > want:
		var extra: AudioStreamPlayer3D = _voices.pop_back()
		extra.queue_free()
	while _voices.size() < want:
		var player := AudioStreamPlayer3D.new()
		player.bus = SFX_BUS
		# the prototype is not a spatial mix: it computes one gain from the distance to the
		# player and plays the sound flat (audio.ts volAt). The pan comes from the position,
		# the level from the same linear falloff the prototype uses.
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		player.panning_strength = 1.0
		player.max_distance = map.hear_range if map != null else 14.0
		player.unit_size = 1.0
		add_child(player)
		_voices.append(player)


## How many voices are sounding right now. The bench and the test read this.
func active_voices() -> int:
	var n := 0
	for player in _voices:
		if player.playing:
			n += 1
	return n


func voice_limit() -> int:
	return _voices.size()


func _free_voice() -> AudioStreamPlayer3D:
	for player in _voices:
		if not player.playing:
			return player
	return null


# --- playing ---------------------------------------------------------------------------

## Play a sound by id at a world point. Without a point it is a screen sound, played at the
## listener so it does not pan. Returns false when the map has no such cue, when the gap for
## that sound has not passed, or when every voice is busy and the cue is not a priority one.
func play(sound_id: StringName, x: float = NAN, y: float = NAN) -> bool:
	if map == null or muted:
		return false
	var cue := map.cue(sound_id)
	if cue.is_empty():
		return false
	var now := Time.get_ticks_msec()
	var gap := float(cue.get("gap", 0.0))
	if gap > 0.0 and _last_ms.has(sound_id):
		if now - int(_last_ms[sound_id]) < int(round(gap * 1000.0)):
			return false
	var player := _free_voice()
	if player == null:
		# a full pool refuses an ordinary sound and takes the quietest voice for a front-end
		# one: a card offer or a button that makes no sound is a bug the player sees, and a
		# combat sound cut short by one is not.
		if not bool(cue.get("priority", false)):
			return false
		player = _quietest_voice()
		if player == null:
			return false
	var stream := _stream(String(cue.get("file", "")))
	if stream == null:
		return false
	_last_ms[sound_id] = now
	player.stream = stream
	last_pitch = _pitch_scale(cue)
	player.pitch_scale = last_pitch
	player.volume_db = linear_to_db(float(cue.get("gain", 1.0)) * _vol_at(x, y)) + _gain_offset(cue)
	player.global_position = _point(x, y)
	player.play()
	_follow_music(sound_id)
	return true


## The pitch this play uses: the cue's own spread in semitones, or the map's. A coin run is the
## place this is heard most - the same sample twelve times in two seconds reads as a machine
## gun - and the prototype got the same thing from five recorded variants of every sound.
func _pitch_scale(cue: Dictionary) -> float:
	var spread: float = float(cue.get("pitch", map.pitch_variation if map != null else 0.0))
	if spread <= 0.0:
		return 1.0
	return pow(2.0, _rng.randf_range(-spread, spread) / 12.0)


## The level this play uses, in decibels on top of the cue's gain.
func _gain_offset(cue: Dictionary) -> float:
	var spread: float = float(cue.get("db", map.gain_variation_db if map != null else 0.0))
	if spread <= 0.0:
		return 0.0
	return _rng.randf_range(-spread, spread)


## The voice to take when the pool is full: the quietest one playing, which is the one the
## player is least likely to be hearing as itself. A free voice is returned first if one
## exists, so this never cuts a sound for no reason.
func _quietest_voice() -> AudioStreamPlayer3D:
	var quietest: AudioStreamPlayer3D = null
	for player in _voices:
		if not player.playing:
			return player
		if quietest == null or player.volume_db < quietest.volume_db:
			quietest = player
	return quietest


## The prototype's volAt: full volume inside a fifth of the range, then a straight falloff to
## nothing at the edge of it.
func _vol_at(x: float, y: float) -> float:
	if is_nan(x) or is_nan(y):
		return 1.0
	var hear: float = map.hear_range if map != null else 14.0
	var p := _player_point()
	var d: float = Vector2(x - p.x, y - p.y).length()
	if d >= hear:
		return 0.0
	return max(0.0, 1.0 - d / hear) * 0.8 + 0.2


## The hero's world position, the point the prototype measures distance from.
func _player_point() -> Vector2:
	var game := get_node_or_null("/root/Game")
	if game != null and game.get("state") != null:
		var st: SimState = game.state
		return Vector2(st.player.x, st.player.y)
	return Vector2.ZERO


## Where a sound sits: the world point it names, or the camera for a screen sound.
func _point(x: float, y: float) -> Vector3:
	if is_nan(x) or is_nan(y):
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		if camera != null:
			return camera.global_position
		return Vector3.ZERO
	return Vector3(x, 1.0, y)


func _stream(path: String) -> AudioStream:
	if path == "":
		return null
	if _streams.has(path):
		return _streams[path] as AudioStream
	var loaded: Resource = load(path)
	if loaded is AudioStream:
		_streams[path] = loaded
		return loaded as AudioStream
	return null


## Drain one frame of simulation events. `sfx` events carry their own sound id; the rest go
## through the map's event table, which is why no event name is written down in this file.
func handle(state: SimState, events: Array) -> void:
	if map == null or events.is_empty():
		return
	for event in events:
		var type: StringName = event.get("type", &"")
		if type == &"sfx":
			play(event.get("name", &""), event.get("x", NAN), event.get("y", NAN))
			continue
		var sound := map.sound_for(type)
		if sound == &"":
			continue
		var x: float = event.get("x", NAN)
		var y: float = event.get("y", NAN)
		if type == &"base_hit" and state != null:
			x = state.player.x
			y = state.player.y
		play(sound, x, y)


# --- the front end: every button -------------------------------------------------------

## A press for every button, wherever it lives. The audio layer watches the tree instead of
## the screens: `node_added` catches a button built by any screen, including one built later,
## and the walk at boot catches the ones the scene already had. Nothing in `ui/` has to know
## that a button makes a sound, which is what lets a screen be rebuilt without losing it.
func _hook_buttons() -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.node_added.connect(_on_node_added)
	_hook_buttons_under(tree.root)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node as BaseButton)


func _hook_buttons_under(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node as BaseButton)
	for child in node.get_children():
		_hook_buttons_under(child)


func _hook_button(button: BaseButton) -> void:
	if button == null or button.has_meta(PRESS_HOOK):
		return
	button.set_meta(PRESS_HOOK, true)
	button.pressed.connect(_on_button_pressed.bind(button))


## The press itself. A muted game is silent, which is the point of the switch. A button the
## map names plays its own cue (the chest is not a tap); everything else plays the tap.
func _on_button_pressed(button: BaseButton) -> void:
	if map == null:
		return
	var cue := map.ui_press if button == null else map.cue_for_button(StringName(button.name))
	if play(cue):
		presses += 1


# --- music -----------------------------------------------------------------------------

func _build_music() -> void:
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.bus = MUSIC_BUS
		_music.name = "Music"
		add_child(_music)


## Start a music context (`menu`, `run`, `boss`) from the map. Already playing that context
## is a no-op, so a screen that re-shows itself does not restart the track.
##
## The lobby's context is the bed rendered as `music_menu`: no kit, the harmony held across
## the bar line, and the loop rendered as a circle, so the loop point is one more bar line
## and not a downbeat (docs/AUDIO.md has the measurements).
func play_music(context: StringName, fade_seconds: float = 0.0) -> bool:
	if map == null:
		return false
	var track := map.track(context)
	if track.is_empty():
		return false
	var stream := _stream(String(track.get("file", "")))
	if stream == null:
		return false
	if _music == null:
		_build_music()
	if _music_context == context and _music.playing:
		return true
	_music_context = context
	_music.stream = stream
	var level := linear_to_db(float(track.get("gain", 1.0)))
	_music.volume_db = level
	_music.play()
	if fade_seconds > 0.0:
		# a bed that comes back after a stinger arrives under the screen instead of on top of
		# it: the fade is on the player, never on the bus, so the player's own Music level is
		# left where they set it
		_music.volume_db = SILENT_DB
		create_tween().tween_property(_music, "volume_db", level, fade_seconds)
	return true


func stop_music() -> void:
	if _music != null:
		_music.stop()
	_music_context = &""


func music_context() -> StringName:
	return _music_context


## A sound id may move the music: the boss arrival starts the boss loop, an end screen goes
## back to the menu. The pairings are data (`AudioDef.music_cues`).
func _follow_music(sound_id: StringName) -> void:
	if map == null:
		return
	var context: StringName = map.music_cues.get(sound_id, &"")
	if context != &"":
		play_music(context)


func _on_run_started(_state: SimState) -> void:
	play_music(&"run")


## The end of a run is a moment, not a cut. The stinger plays alone - the music is out from
## under it - and the lobby bed comes back once the stinger has finished, which is the one
## place in the game where silence is doing work. Which sound is the end of a run is a row in
## the map (`outcome_cues`), so a second end state is data.
##
## The simulation emits its own `run_win` / `game_over` event on the same frame; the cue's
## minimum gap refuses the second play, so the stinger is heard once whichever path asks first.
func _on_run_ended(outcome: StringName) -> void:
	var stinger: StringName = map.outcome_cue(outcome) if map != null else &""
	if stinger == &"":
		play_music(&"menu", _music_fade())
		return
	stop_music()
	play(stinger)
	await get_tree().create_timer(_stream_length(stinger)).timeout
	# a run started while the stinger was playing owns the music now
	var game := get_node_or_null("/root/Game")
	if game != null and game.get("state") != null and not game.state.over:
		return
	play_music(&"menu", _music_fade())


## How long the bed takes to come back. Data, because it is a thing a player feels.
func _music_fade() -> float:
	return map.music_fade_seconds if map != null else 0.0


## How long a cue's file is, in seconds. Zero for a cue the map does not have.
func _stream_length(sound_id: StringName) -> float:
	if map == null:
		return 0.0
	var stream := _stream(String(map.cue(sound_id).get("file", "")))
	return stream.get_length() if stream != null else 0.0


func _on_run_abandoned() -> void:
	play_music(&"menu", _music_fade())


# --- switches and settings -------------------------------------------------------------

func set_muted(value: bool) -> void:
	if muted == value:
		return
	muted = value
	_apply_levels()
	settings_changed.emit()
	_save()


func set_music_on(value: bool) -> void:
	if music_on == value:
		return
	music_on = value
	_apply_levels()
	settings_changed.emit()
	_save()


func set_haptics_on(value: bool) -> void:
	if haptics_on == value:
		return
	haptics_on = value
	settings_changed.emit()
	_save()


func set_battery_saver(value: bool) -> void:
	if battery_saver == value:
		return
	battery_saver = value
	_apply_levels()
	settings_changed.emit()
	_save()


func toggle_muted() -> void:
	set_muted(not muted)


func toggle_music() -> void:
	set_music_on(not music_on)


## One place for `Services` to push a loaded save into the mixer, so a restart sounds like
## the last session did (T7.3).
func apply_settings(values: Dictionary) -> void:
	muted = bool(values.get("muted", muted))
	music_on = bool(values.get("music", music_on))
	haptics_on = bool(values.get("haptics", haptics_on))
	battery_saver = bool(values.get("battery_saver", battery_saver))
	_apply_levels()
	settings_changed.emit()


func _save() -> void:
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_method("save_settings"):
		services.save_settings()


## One short vibration, in milliseconds. The caller passes a length from the balance
## (`haptic_ms_tap` or `haptic_ms_heavy`), so the feel is data. A no-op off mobile, with
## haptics off, or in a build with no motor.
func haptic(ms: int) -> void:
	if not haptics_on or not OS.has_feature("mobile"):
		return
	if ms > 0:
		Input.vibrate_handheld(ms)
