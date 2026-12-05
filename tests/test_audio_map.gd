extends SceneTree
## Proves T7.2: the audio map covers every sound the game can ask for, every file the
## manifest lists exists at its stated length and format, the mixer is the prototype's, and
## sixty deaths in one frame stay inside the fourteen voice pool without clipping.
##
##   godot --headless --path . --script tests/test_audio_map.gd
##
## Nothing here needs a GPU or a speaker: the bus levels, the pool and the gap are all state
## the audio server and the pool expose.
##
## Exit: 0 pass, 1 failure.

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
const ASSETS_DOC := "res://docs/ASSETS.md"

var failures := 0
var checks := 0
var phase := 0
var map: AudioDef = null
var sfx: Node = null


func _initialize() -> void:
	# the autoloads are in the tree but their `_ready` has not run yet, so the buses and the
	# pool do not exist until the first frame; `_process` does the checking
	pass


func _process(_delta: float) -> bool:
	phase += 1
	if phase < 2:
		return false
	_run()
	return true


func _run() -> void:
	var reg := DataRegistry.load_all("res://data")
	_check(reg.problems.is_empty(), "the data set does not validate: %s" % str(reg.problems))
	if not reg.problems.is_empty():
		_finish()
		return
	var ids: Array = reg.audio.keys()
	ids.sort()
	map = reg.audio[ids[0]] as AudioDef
	_check(map != null, "the registry has no AudioDef")
	if map == null:
		_finish()
		return
	sfx = get_root().get_node_or_null("Sfx")
	_check(sfx != null, "there is no Sfx autoload")
	if sfx == null:
		_finish()
		return
	sfx.use_map(map)
	_check_manifest()
	_check_map()
	_check_sim_names()
	_check_mixer()
	_check_pool()
	_check_gap()
	_check_distance()
	_check_music()
	_finish()


# --- the manifest ----------------------------------------------------------------------

## Every row of ASSETS.md 12.1 exists at its stated length, mono 44.1 kHz 16 bit, and every
## row of 12.2 is an OGG of its stated length.
func _check_manifest() -> void:
	var text := _read(ASSETS_DOC)
	var rows := 0
	for line in text.split("\n"):
		var cells := line.split("|")
		if cells.size() < 6:
			continue
		var path := cells[2].strip_edges().trim_prefix("`").trim_suffix("`")
		if not path.begins_with("assets/audio/sfx/") or not path.ends_with(".wav"):
			continue
		rows += 1
		var seconds := float(cells[4].strip_edges())
		# the manifest states the source format, so the WAV header is what gets checked, not
		# the import settings a build may compress with
		var header := _wav_header("res://%s" % path)
		_check(header["ok"], "%s is not a readable WAV" % path)
		if not header["ok"]:
			continue
		_check(absf(float(header["seconds"]) - seconds) < 0.0005,
			"%s is %.4fs, the manifest says %.2fs" % [path, header["seconds"], seconds])
		_check(int(header["rate"]) == 44100, "%s is %d Hz, not 44100" % [path, header["rate"]])
		_check(int(header["channels"]) == 1, "%s has %d channels, the manifest says mono" % [path, header["channels"]])
		_check(int(header["bits"]) == 16, "%s is %d bit, not 16" % [path, header["bits"]])
		_check(load("res://%s" % path) is AudioStreamWAV, "%s does not load as an AudioStreamWAV" % path)
	_check(rows == 49, "the manifest lists %d sound rows, expected 49" % rows)

	var music_rows := 0
	for line in text.split("\n"):
		var cells := line.split("|")
		if cells.size() < 6:
			continue
		var path := cells[1].strip_edges().trim_prefix("`").trim_suffix("`")
		if not path.begins_with("assets/audio/music/") or not path.ends_with(".ogg"):
			continue
		music_rows += 1
		var stated := _stated_music_seconds(cells[3])
		var stream := load("res://%s" % path) as AudioStreamOggVorbis
		_check(stream != null, "%s does not load as an AudioStreamOggVorbis" % path)
		if stream == null:
			continue
		_check(absf(stream.get_length() - stated) < 0.1,
			"%s is %.2fs, the manifest says %.0fs" % [path, stream.get_length(), stated])
		_check(stream.loop, "%s does not loop; the manifest wants a loop at bar 0" % path)
	_check(music_rows == 3, "the manifest lists %d music rows, expected 3" % music_rows)


func _stated_music_seconds(cell: String) -> float:
	return float(cell.strip_edges().split(" ")[0])


## The facts the manifest states about a sound file, read from its RIFF header.
func _wav_header(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false}
	var head := f.get_buffer(44)
	if head.size() < 44 or head.slice(0, 4).get_string_from_ascii() != "RIFF" or head.slice(8, 12).get_string_from_ascii() != "WAVE":
		return {"ok": false}
	var channels: int = head.decode_u16(22)
	var rate: int = head.decode_u32(24)
	var bits: int = head.decode_u16(34)
	var data_bytes: int = head.decode_u32(40)
	var frames: float = float(data_bytes) / float(maxi(channels * (bits / 8), 1))
	return {
		"ok": true,
		"channels": channels,
		"rate": rate,
		"bits": bits,
		"seconds": frames / float(maxi(rate, 1)),
	}


# --- the map ---------------------------------------------------------------------------

func _check_map() -> void:
	_check(map.cues.size() >= 49, "the map has %d cues, fewer than the 49 sounds" % map.cues.size())
	for id in map.cues:
		var cue: Dictionary = map.cues[id]
		var path := String(cue.get("file", ""))
		_check(FileAccess.file_exists(path), "cue %s points at %s, which does not exist" % [id, path])
		_check(float(cue.get("gain", 0.0)) > 0.0, "cue %s has no gain" % id)
	for type in map.events:
		_check(map.cues.has(map.events[type]),
			"event %s plays %s, which is not a cue" % [type, map.events[type]])
	# every WAV in the folder is reachable, so nothing ships that can never sound
	var dir := DirAccess.open(SFX_DIR)
	var files := 0
	if dir != null:
		for f in dir.get_files():
			if f.get_extension() != "wav":
				continue
			files += 1
			var used := false
			for id in map.cues:
				if String(map.cues[id].get("file", "")) == SFX_DIR + f:
					used = true
					break
			_check(used, "%s has no cue, so it ships and never sounds" % f)
	_check(files == 49, "the sfx folder holds %d WAVs, expected 49" % files)


## Every sound id the simulation emits has a cue: the sim names a sound, the map decides what
## it is, and a name the map does not know is a silent event nobody would notice.
func _check_sim_names() -> void:
	var names: Array[String] = []
	for file in DirAccess.get_files_at("res://sim"):
		if file.get_extension() != "gd":
			continue
		var text := _read("res://sim/%s" % file)
		var parts := text.split("add_sfx(st, &\"")
		for i in range(1, parts.size()):
			var name := parts[i].split("\"")[0]
			if name != "":
				names.append(name)
	_check(names.size() >= 8, "found only %d sound names in sim/" % names.size())
	for name in names:
		_check(map.cues.has(StringName(name)), "sim/ emits %s, which the map has no cue for" % name)


# --- the mixer -------------------------------------------------------------------------

func _check_mixer() -> void:
	var sfx_idx := AudioServer.get_bus_index("Sfx")
	var music_idx := AudioServer.get_bus_index("Music")
	_check(sfx_idx >= 0, "there is no Sfx bus")
	_check(music_idx >= 0, "there is no Music bus")
	if sfx_idx < 0 or music_idx < 0:
		return
	# the prototype: effects at out.gain * sfxVolume, music at out.gain * VOLUME
	var want_sfx := linear_to_db(map.master_gain * map.sfx_gain)
	var want_music := linear_to_db(map.master_gain * map.music_gain)
	_check(absf(AudioServer.get_bus_volume_db(sfx_idx) - want_sfx) < 0.01,
		"the Sfx bus is at %.2f dB, the prototype's mix is %.2f dB" % [
			AudioServer.get_bus_volume_db(sfx_idx), want_sfx])
	_check(absf(AudioServer.get_bus_volume_db(music_idx) - want_music) < 0.01,
		"the Music bus is at %.2f dB, the prototype's mix is %.2f dB" % [
			AudioServer.get_bus_volume_db(music_idx), want_music])
	_check(absf(map.master_gain - 0.5) < 0.001, "the master gain is not the prototype's 0.5")
	_check(absf(map.music_gain - 0.42) < 0.001, "the music gain is not the prototype's 0.42")
	var master := AudioServer.get_bus_index("Master")
	var compressor := false
	for i in range(AudioServer.get_bus_effect_count(master)):
		if AudioServer.get_bus_effect(master, i) is AudioEffectCompressor:
			compressor = true
	_check(compressor, "the Master bus has no compressor, so sixty deaths can clip")


# --- the pool --------------------------------------------------------------------------

## A wave of sixty deaths in one frame: the pool never exceeds fourteen voices, and the
## per-sound gap means they do not all start at once.
func _check_pool() -> void:
	_check(sfx.voice_limit() == 14, "the pool holds %d voices, the budget is 14" % sfx.voice_limit())
	var game := get_root().get_node_or_null("Game")
	_check(game != null, "there is no Game autoload to build a run")
	if game == null:
		return
	game.start_run(&"threat", 0, 2026)
	var st: SimState = game.state
	_check(st != null, "the run did not start")
	if st == null:
		return
	var events: Array = []
	for i in range(60):
		events.append({"type": &"enemy_died", "x": st.player.x + float(i % 6), "y": st.player.y, "boss": false, "kind": &"warrior"})
	var started := 0
	var before: int = sfx.active_voices()
	sfx.handle(st, events)
	var after: int = sfx.active_voices()
	started = maxi(0, after - before)
	_check(after <= 14, "60 deaths left %d voices sounding, over the pool of 14" % after)
	_check(started <= 14, "60 deaths started %d voices at once" % started)
	# the same frame again, with no time passed: the gap holds every one of them back
	sfx.handle(st, events)
	_check(sfx.active_voices() <= after + 1, "a second burst in the same frame started more voices")
	game.abandon_run()


func _check_gap() -> void:
	# the map's gaps are the prototype's MIN_GAP, and a gap of 0.05 s means the second call in
	# the same millisecond is refused
	var id := &"enemy_die"
	_check(float(map.cue(id).get("gap", 0.0)) > 0.0, "enemy_die has no minimum gap")
	sfx.play(id, 0.0, 0.0)
	var second: bool = sfx.play(id, 0.0, 0.0)
	_check(not second, "a second enemy_die played inside its minimum gap")
	OS.delay_msec(120)
	_check(sfx.play(id, 0.0, 0.0), "enemy_die still refuses to play after its gap")
	_check(sfx.play(&"no_such_sound") == false, "a sound id the map does not have played anyway")


func _check_distance() -> void:
	# the prototype's volAt: full volume at the hero, nothing at the edge of the hear range
	var near: float = sfx._vol_at(0.0, 0.0)
	var far: float = sfx._vol_at(map.hear_range + 1.0, 0.0)
	_check(absf(near - 1.0) < 0.001, "a sound at the hero is %.2f, not 1.0" % near)
	_check(far == 0.0, "a sound past the hear range is %.2f, not silent" % far)


func _check_music() -> void:
	_check(sfx.play_music(&"run"), "the run track did not start")
	_check(sfx.music_context() == &"run", "the music context is not run")
	_check(sfx.play_music(&"menu"), "the menu track did not start")
	_check(sfx.music_context() == &"menu", "the music context is not menu")
	sfx.stop_music()


# --- helpers ---------------------------------------------------------------------------

func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("test_audio_map: FAIL %s" % message)


func _finish() -> void:
	if failures == 0:
		print("test_audio_map: %d checks, 0 failures" % checks)
		print("test_audio_map: RESULT: PASS")
	else:
		print("test_audio_map: %d checks, %d failures" % [checks, failures])
		print("test_audio_map: RESULT: FAIL")
	quit(1 if failures > 0 else 0)
