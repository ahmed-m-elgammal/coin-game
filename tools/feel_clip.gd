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
##   --kill N        at burst start, kill the N enemies nearest the player through the
##                   simulation's own damage path, so the death and the loot arc land on
##                   frame one (default 0)
##   --run 0|1       start the run through the title screen's own Play button instead of the
##                   bench attach, so the live HUD is on camera; --seconds then fast forwards
##                   the simulation without rendering before the burst (default 0)
##   --offer 0|1     in --run mode, stop the fast forward at the first card offer and hold it
##                   on the sheet, so a burst can watch the reveal (default 1)
##
## Exit: 0 every frame captured, 2 a frame could not be written.

const WORLD := "res://scenes/world.tscn"
const SCREEN := "HUD/SafeArea/Screen/"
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
var _st: SimState = null
var _flashing := true
var _shake := true
var _trauma := 0.0
var _kill := 0
var _run := false
var _offer := true
var _zoom := 1.0
var _zooms: PackedFloat64Array = PackedFloat64Array()
var _played := false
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
			"--flashing":
				_flashing = value != "0"
			"--shake":
				_shake = value != "0"
			"--trauma":
				_trauma = float(value)
			"--kill":
				_kill = int(value)
			"--run":
				_run = value != "0"
			"--zooms":
				for part in value.split(","):
					_zooms.append(float(part))
			"--zoom":
				_zoom = float(value)
			"--offer":
				_offer = value != "0"
		i += 1
	var packed := load(WORLD) as PackedScene
	_world = packed.instantiate()
	_world.autostart = false
	_world.autopilot = true
	_world.show_debug = _debug
	get_root().add_child(_world)
	if _run:
		return
	var st: SimState = Bench.play_to_wave(_seed, _wave)
	if _seconds > 0.0:
		Bench.advance(st, _seconds)
	_st = st
	_world.attach(st)
	# the front end's title screen sits over the board; a clip of the run hides it
	var layer := _world.get_node_or_null(SCREEN.trim_suffix("/")) as CanvasItem
	if layer != null:
		layer.visible = false
	if not _hud:
		var hud := _world.get_node_or_null("HUD") as CanvasLayer
		if hud != null:
			hud.visible = false
	print("feel_clip: wave %d, %d enemies, capturing %d frames, every %d" % [
		st.wave, st.enemies.size(), _frames, _every,
	])


func _process(_delta: float) -> bool:
	if _taken >= _frames:
		print("feel_clip: at capture zoom %.2f, view %.1f world units tall" % [_world.rig.zoom, _world.rig.camera.size])
		print("feel_clip: %d frames at %s" % [_taken, _prefix])
		quit(0)
		return true
	_tick += 1
	if _tick == 2 and _world.showcase and _st != null:
		_world.attach(_st)  # the title's backdrop run lands after boot; the clip is of the real run
	if _tick == 2:
		print("feel_clip: run camera zoom %.2f, view %.1f world units tall" % [_world.rig.zoom, _world.rig.camera.size])
	if _tick == 1:
		Accessibility.flashing_on = _flashing
		Accessibility.shake_on = _shake
	if _tick == 3 and _trauma > 0.0:
		_world.rig.add_trauma(_trauma)
	if _tick == 2 and _zoom != 1.0:
		_world.rig.zoom = _zoom
		_world.rig._apply_viewport()
	if _run and not _played:
		if _tick < 6:
			return false
		var title := _world.get_node_or_null(SCREEN + "Title")
		var play := title.find_child("Play", true, false) as Button if title != null else null
		if play == null:
			printerr("feel_clip: the title screen has no Play button")
			quit(2)
			return true
		play.pressed.emit()
		_played = true
		print("feel_clip: Play pressed, run starting")
		_fast_forward()
		return false
	# warm frames let the rig settle on the player before the burst starts
	var warm: int = 2 if _run and _offer else 8
	if _tick <= warm:
		if _tick == warm:
			var st: SimState = _world.state
			if st != null and _flash:
				for e in st.enemies:
					e.hit = st.bal.enemy_hit_flash
			if st != null and _kill > 0:
				_kill_nearest(st, _kill)
		return false
	if (_tick - warm) % _every != 0:
		return false
	_capture()
	return false


## Kill the N live enemies nearest the player with the call the towers make, so the death
## corpse, the flash and the coin_fly arc are the game's own, only timed for the capture.
func _kill_nearest(st: SimState, count: int) -> void:
	var by_distance: Array = st.enemies.duplicate()
	by_distance.sort_custom(func(a, b: Variant) -> bool:
		var da: float = (a.x - st.player.x) ** 2 + (a.y - st.player.y) ** 2
		var db: float = (b.x - st.player.x) ** 2 + (b.y - st.player.y) ** 2
		return da < db)
	var tower: Variant = st.buildings[0] if not st.buildings.is_empty() else null
	var killed := 0
	for e in by_distance:
		if killed >= count:
			break
		if e.dead:
			continue
		Enemies.damage_enemy(st, e, e.hp + 1.0, tower, "archer")
		killed += 1


## Steps the just-started run for --seconds of simulation without rendering, the way
## ui_shot plays a run forward: a burst does not wait on a wall-clock wave.
func _fast_forward() -> void:
	if _seconds <= 0.0:
		return
	var game: Node = get_root().get_node_or_null("/root/Game")
	var st: SimState = game.state if game != null else null
	if st == null:
		return
	# the world's own stepping would double-step the state while the fast forward drives it
	_world.set_physics_process(false)
	var dt: float = Sim.step_dt(st)
	var steer := PackedFloat64Array([0.0, 0.0])
	var steps: int = int(_seconds * 60.0)
	for i in range(steps):
		if st.over:
			break
		SimAutopilot.steer(st, steer)
		game.step(dt, steer[0], steer[1])
		if st.offer_active and _offer:
			# an offer pauses the run: leave it on the sheet, so a burst can watch the reveal
			_world.autopilot = false
			break
		SimAutopilot.economy(st)
		SimAutopilot.resolve_offer(st)
	_world.set_physics_process(true)
	_world._sync_player(true)
	print("feel_clip: fast forwarded to wave %d, %d enemies, %.0f coins" % [st.wave, st.enemies.size(), st.player.coins])


## How much of the board a camera setting keeps on screen: the share of the build plots and
## of the enemy spawn ring that project inside the viewport, and the hero's height in pixels.
func _report_coverage() -> void:
	var st: SimState = _world.state
	var cam: Camera3D = _world.rig.camera
	var rect := get_root().get_visible_rect()
	var pads_in := 0
	for pad in st.pads:
		if rect.has_point(cam.unproject_position(Vector3(pad.x, 0.0, pad.y))):
			pads_in += 1
	var ring_in := 0
	var ring_n := 36
	for k in ring_n:
		var a := TAU * float(k) / float(ring_n)
		var at := Vector3(st.bal.base_x + cos(a) * st.bal.world_spawn_radius, 0.0, st.bal.base_y + sin(a) * st.bal.world_spawn_radius)
		if rect.has_point(cam.unproject_position(at)):
			ring_in += 1
	# the same count with the camera parked on the castle, which is where a build decision is made
	var rig_at: Vector3 = _world.rig.global_position
	_world.rig.global_position = Vector3(st.bal.base_x, 0.0, st.bal.base_y)
	var castle_pads := 0
	var ring_pads := 0
	for pad in st.pads:
		if Vector2(pad.x - st.bal.base_x, pad.y - st.bal.base_y).length() < st.bal.world_spawn_radius:
			ring_pads += 1
			if rect.has_point(cam.unproject_position(Vector3(pad.x, 0.0, pad.y))):
				castle_pads += 1
	var ring_castle := 0
	for k in ring_n:
		var a2 := TAU * float(k) / float(ring_n)
		var at2 := Vector3(st.bal.base_x + cos(a2) * st.bal.world_spawn_radius, 0.0, st.bal.base_y + sin(a2) * st.bal.world_spawn_radius)
		if rect.has_point(cam.unproject_position(at2)):
			ring_castle += 1
	_world.rig.global_position = rig_at
	print("feel_clip: castle-centred: pads inside spawn ring on screen %d/%d, spawn ring on screen %d/%d" % [castle_pads, ring_pads, ring_castle, ring_n])
	var foot := cam.unproject_position(_world._player.global_position)
	var head := cam.unproject_position(_world._player.global_position + Vector3(0.0, 1.0, 0.0))
	print("feel_clip: zoom %.2f view %.1f world units tall, pads %d/%d on screen, spawn ring %d/%d, 1 world unit up = %.1f px" % [
		_zoom, cam.size, pads_in, st.pads.size(), ring_in, ring_n, foot.y - head.y,
	])


func _capture() -> void:
	# one process, one moment: --zooms steps the camera between frames of the same sim, so a
	# side by side compares the camera and nothing else
	if _taken < _zooms.size():
		_zoom = _zooms[_taken]
		_world.rig.zoom = _zoom
		_world.rig._apply_viewport()
	await RenderingServer.frame_post_draw
	if _zoom != 1.0 or _taken < _zooms.size():
		_report_coverage()
	var img := get_root().get_texture().get_image()
	var path := "%s%03d.png" % [_prefix, _taken]
	var err := img.save_png(path)
	if err != OK:
		printerr("feel_clip: could not write %s (error %d)" % [path, err])
		quit(2)
		return
	_taken += 1
