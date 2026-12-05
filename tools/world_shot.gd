extends SceneTree
## Renders the world and saves a PNG, for the screenshots E5 is judged on.
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##       --resolution 1280x720 --script tools/world_shot.gd -- --wave 3 --shot /tmp/world.png
##
## Flags after `--`:
##   --wave N        play the run with the bench autopilot until wave N has spawned
##   --enemies N     after that, spawn N extra enemies around the castle so a big wave is on
##                   screen at once (the perf number T5.4 is about, not a wave the curve makes)
##   --seconds S     keep the world running for S seconds of simulation before the capture
##   --shot PATH     where to write the PNG (default /tmp/world.png)
##   --debug 0|1     hide or show the sector/readout overlay (default 1)
##   --seed N        the run's seed (default 2026)
##
## Exit: 0 captured, 2 could not capture.

const WORLD := "res://scenes/world.tscn"
const Bench := preload("res://tools/world_bench.gd")

var _wave := 3
var _extra := 0
var _seconds := 0.0
var _shot := "/tmp/world.png"
var _debug := true
var _seed := 2026
var _board := false
var _world: Node = null
var _frames := 0
var _warm := 8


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
			"--enemies":
				_extra = int(value)
			"--seconds":
				_seconds = float(value)
			"--shot":
				_shot = value
			"--debug":
				_debug = value != "0"
			"--seed":
				_seed = int(value)
			"--board":
				_board = true
		i += 1
	var st: SimState = Bench.play_to_wave(_seed, _wave)
	if _board:
		Bench.clean_board(st)
	if _extra > 0:
		Bench.spawn_ring(st, _extra)
	if _seconds > 0.0:
		Bench.advance(st, _seconds)
	var packed := load(WORLD) as PackedScene
	_world = packed.instantiate()
	_world.autostart = false
	_world.autopilot = false
	_world.show_debug = _debug
	get_root().add_child(_world)
	_world.attach(st)
	# this tool is about the world, not the screens on top of it
	var hud := _world.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = false
	print("world: wave %d, %d enemies, %d pads, %d buildings, %d props" % [
		st.wave, st.enemies.size(), st.pads.size(), st.buildings.size(), st.props.size(),
	])


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == _warm:
		_capture()
		return false
	return false


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	var err := img.save_png(_shot)
	if err != OK:
		printerr("world_shot: could not write %s (error %d)" % [_shot, err])
		quit(2)
		return
	print("world_shot: %s %dx%d" % [_shot, img.get_width(), img.get_height()])
	quit(0)
