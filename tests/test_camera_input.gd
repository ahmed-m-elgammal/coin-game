extends SceneTree
## Proves the two E1 claims a screenshot cannot show on its own.
##
##   godot --headless --script tests/test_camera_input.gd
##
## 1. Framing. Rig.size_for_viewport() is the prototype's resize(): half_h =
##    max(6.5, 5.2 * h / w), size = 2 * half_h. The two reference viewports are asserted
##    against the numbers worked out from the prototype's own formula, so a change to either
##    has to be a deliberate one.
## 2. Input. Rig.screen_to_world_dir() must give the same world direction as the
##    prototype's screenToWorld() at its 45 degree yaw, and must rotate with the camera at any
##    other yaw. That is the whole of T1.3's "at any camera yaw".
##
## Exit: 0 pass, 1 failure.

## Preloaded rather than referenced by class_name: a fresh clone has no global class cache
## until the first import, and a test that only parses after an editor scan is a test that
## fails in CI for the wrong reason.
const Rig = preload("res://render/camera_rig.gd")

const EPS := 1e-5
## The prototype's camera offset (view.ts CAM_OFFSET) and its 45 degree yaw.
const CAM_OFFSET := Vector3(12.0, 14.0, 12.0)

var failures := 0
var checks := 0


func _initialize() -> void:
	# the checks need a camera that is inside the tree, so they run on the first frame
	pass


func _process(_delta: float) -> bool:
	var camera := Camera3D.new()
	get_root().add_child(camera)
	_check_framing()
	_check_zoom_cap()
	_check_prototype_equivalence(camera)
	_check_yaw_invariance(camera)
	_check_magnitude(camera)
	print("checks: %d, failures: %d" % [checks, failures])
	print("RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
	return true


func _check_framing() -> void:
	# 375x812: half_h = 5.2 * 812 / 375 = 11.2587, so size = 22.5173
	_expect(Rig.size_for_viewport(Vector2(375, 812)), 22.519466, "portrait ortho size")
	# 1280x720: half_h = max(6.5, 2.925) = 6.5, so size = 13.0
	_expect(Rig.size_for_viewport(Vector2(1280, 720)), 13.0, "landscape ortho size")
	# 1:1 is the crossover: 5.2 * 1 = 5.2, so the 6.5 floor wins
	_expect(Rig.size_for_viewport(Vector2(720, 720)), 13.0, "square viewport uses the floor")
	# a degenerate viewport must not produce a zero size
	_expect(Rig.size_for_viewport(Vector2.ZERO), 13.0, "degenerate viewport falls back")


## The run zoom may not crop the design width. `size_for_viewport` keeps half_w at 5.2 on a
## portrait screen and the zoom divides that away, so a zoom above 1 shows less than the design
## width: at 400x667 (the design viewport of a 702x1170 phone) a zoom of 1.4 shows 7.4 units
## where the clearing is 12.4 across. The cap is the zoom that still shows 5.2 half-units.
func _check_zoom_cap() -> void:
	_expect(Rig.zoom_for_viewport(Vector2(400, 667), 1.4), 1.0, "a phone in portrait caps the run zoom at 1.0")
	_expect(Rig.zoom_for_viewport(Vector2(375, 812), 1.4), 1.0, "a taller phone caps at 1.0 too")
	_expect(Rig.zoom_for_viewport(Vector2(1280, 720), 1.4), 1.4, "landscape keeps the run zoom")
	_expect(Rig.zoom_for_viewport(Vector2(2560, 1080), 1.4), 1.4, "an ultrawide keeps the run zoom")
	# 720x720: half_h 6.5 from the floor, half_w 6.5, so the cap is 6.5 / 5.2 = 1.25
	_expect(Rig.zoom_for_viewport(Vector2(720, 720), 1.4), 1.25, "a square viewport caps at 1.25")
	_expect(Rig.zoom_for_viewport(Vector2(1280, 720), 0.95), 0.95, "a zoom below 1 is never raised")
	_expect(Rig.zoom_for_viewport(Vector2.ZERO, 1.4), 1.4, "degenerate viewport falls back")


## The prototype's screenToWorld() (src/main.ts), kept verbatim in shape so the comparison is
## against the thing being ported and not against my own reading of it.
func _prototype_screen_to_world(s: Vector2) -> Vector2:
	var mag := s.length()
	if mag == 0.0:
		return Vector2.ZERO
	var sin_elevation := CAM_OFFSET.y / CAM_OFFSET.length()
	var sy := s.y / sin_elevation
	var wx := (s.x + sy) / sqrt(2.0)
	var wy := (sy - s.x) / sqrt(2.0)
	var wm := Vector2(wx, wy).length()
	return Vector2(wx, wy) / wm * mag


func _check_prototype_equivalence(camera: Camera3D) -> void:
	camera.transform = Transform3D(Transform3D().looking_at(-CAM_OFFSET, Vector3.UP).basis, CAM_OFFSET)
	var samples := [
		Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0),
		Vector2(1, 1).normalized(), Vector2(-0.5, 0.25), Vector2(0.3, -0.9),
	]
	for s: Vector2 in samples:
		var want := _prototype_screen_to_world(s)
		var got := Rig.screen_to_world_dir(camera, s)
		_expect(got.x, want.x, "prototype x for %s" % s)
		_expect(got.z, want.y, "prototype z for %s" % s)
		_expect(got.y, 0.0, "stays on the ground plane for %s" % s)


func _check_yaw_invariance(camera: Camera3D) -> void:
	var s := Vector2(0.0, -1.0)
	var base := Rig.screen_to_world_dir(camera, s)
	for degrees: float in [15.0, 30.0, 90.0, 135.0, 200.0, 300.0]:
		var rig := Node3D.new()
		rig.rotation.y = deg_to_rad(degrees)
		get_root().add_child(rig)
		camera.reparent(rig, false)
		var got := Rig.screen_to_world_dir(camera, s)
		var want := base.rotated(Vector3.UP, deg_to_rad(degrees))
		_expect(got.x, want.x, "yaw %d keeps screen-up mapped, x" % int(degrees))
		_expect(got.z, want.z, "yaw %d keeps screen-up mapped, z" % int(degrees))
		camera.reparent(get_root(), false)
		rig.queue_free()
		camera.transform = Transform3D(Transform3D().looking_at(-CAM_OFFSET, Vector3.UP).basis, CAM_OFFSET)


func _check_magnitude(camera: Camera3D) -> void:
	# a partial drag must stay partial: the prototype renormalises to the input magnitude
	var got := Rig.screen_to_world_dir(camera, Vector2(0.0, -0.4))
	_expect(got.length(), 0.4, "half drag gives half a unit")
	# and a full diagonal drag clamps to 1 instead of reaching sqrt(2)
	got = Rig.screen_to_world_dir(camera, Vector2(1.0, 1.0))
	_expect(got.length(), 1.0, "diagonal drag clamps to 1")
	# zero in, zero out, so a released stick cannot walk the unit
	got = Rig.screen_to_world_dir(camera, Vector2.ZERO)
	_expect(got.length(), 0.0, "zero input gives zero")


func _expect(got: float, want: float, label: String) -> void:
	checks += 1
	if absf(got - want) > EPS:
		failures += 1
		printerr("FAIL %s: got %f want %f" % [label, got, want])
