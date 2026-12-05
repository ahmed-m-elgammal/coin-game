extends SceneTree
## Renders a burst of consecutive frames of a real run, for the motion evidence a feel
## change is judged on: a hit flash, a coin arc, a pad pop. `tools/world_shot.gd` proves a
## still; this proves a beat.
##
##   xvfb-run -a -s "-screen 0 375x812x24" godot --rendering-driver opengl3 \
##       --resolution 375x812 --script tools/feel_clip.gd -- \
##       --wave 5 --frames 45 --every 2 --prefix /tmp/feel/f
##
## then `ffmpeg -framerate 30 -i /tmp/feel/f%03d.png clip.mp4`.
##
## Flags after `--`:
##   --wave N        play the run with the bench autopilot until wave N has spawned
##   --seconds S     keep simulating S seconds before the first captured frame, so the
##                   moment of the burst can be chosen inside the wave
##   --frames N      how many frames to capture (default 30)
##   --every N       capture every Nth rendered frame (default 2, so 30 fps from 60)
##   --prefix PATH   frames are written as PATH%03d.png (default /tmp/feel/f)
##   --seed N        the run's seed (default 2026)
##   --debug 0|1     hide or show the sector/readout overlay (default 0)
##   --hud 0|1       hide or show the HUD layer (default 1)
##   --flash 0|1     at burst start, set every enemy's `hit` to the balance flash time, so
##                   the hit feedback lands on frame one of the clip instead of whenever a
##                   wave happens to strike (default 0)
##
## Exit: 0 every frame captured, 2 a frame could not be written.

const WORLD := "res://scenes/world.tscn"
const Bench := preload("res://tools/world_bench.gd")

var _wave := 5
var _seconds := 0.0
var _frames := 30
var _every := 2
var _prefix := "/tmp/feel/f"
var _seed := 2026
var _debug := false
var _hud := true
var _flash := false
var _world: Node = null
var _tick := 0
var _taken := 0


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
			"--wave":
				_wave = int(value)
			"--seconds":
				_seconds = float(value)
			"--frames":
				_frames = int(value)
			"--every":
				_every = int(value)
			"--prefix":
				_prefix = value
			"--seed":
				_seed = int(value)
			"--debug":
				_debug = value != "0"
			"--hud":
				_hud = value != "0"
			"--flash":
				_flash = value != "0"
		i += 1
	var st: SimState = Bench.play_to_wave(_seed, _wave)
	if _seconds > 0.0:
		Bench.advance(st, _seconds)
	var packed := load(WORLD) as PackedScene
	_world = packed.instantiate()
	_world.autostart = false
	_world.autopilot = true
	_world.show_debug = _debug
	get_root().add_child(_world)
	_world.attach(st)
	if not _hud:
		var hud := _world.get_node_or_null("HUD") as CanvasLayer
		if hud != null:
			hud.visible = false
	print("feel_clip: wave %d, %d enemies, capturing %d frames, every %d" % [
		st.wave, st.enemies.size(), _frames, _every,
	])


func _process(_delta: float) -> bool:
	if _taken >= _frames:
		print("feel_clip: %d frames at %s" % [_taken, _prefix])
		quit(0)
		return true
	_tick += 1
	# warm frames let the rig settle on the player before the burst starts
	if _tick <= 8:
		if _tick == 8 and _flash:
			var st: SimState = _world.state
			for e in st.enemies:
				e.hit = st.bal.enemy_hit_flash
		return false
	if (_tick - 8) % _every != 0:
		return false
	_capture()
	return false


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var path := "%s%03d.png" % [_prefix, _taken]
	var err := img.save_png(path)
	if err != OK:
		printerr("feel_clip: could not write %s (error %d)" % [path, err])
		quit(2)
		return
	_taken += 1
