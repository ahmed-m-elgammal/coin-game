## CameraRig: the orthographic isometric camera, framed exactly like the prototype.
##
## The numbers are fixed by docs/ARCHITECTURE.md section 11 and port plan 2.4: the rig sits
## on the ground under its target, the Camera3D child sits at local (12, 14, 12) looking at
## the rig, which is the prototype's 45 degree yaw and 39.5 degree elevation. Projection is
## orthogonal with KEEP_HEIGHT, and size = 2 * half_h with half_h = max(6.5, 5.2 * h / w),
## recomputed on every viewport resize, so portrait keeps a minimum width instead of cropping
## the pad ring. A run's zoom is applied on top of that size but capped so the design width is
## always in view (`zoom_for_viewport`): an uncapped zoom crops the clearing on a phone.
##
## The rig also owns the screen to world conversion, because the camera is the only thing that
## knows the yaw. Port plan 2.4 says the prototype's three lines of trig become one line here.
class_name CameraRig
extends Node3D

## The prototype's camera offset from its target (view.ts CAM_OFFSET).
const OFFSET := Vector3(12.0, 14.0, 12.0)
## The prototype's sun offset from the player (view.ts: sun.position.set(tx - 6, 16, tz + 4)).
const SUN_OFFSET := Vector3(-6.0, 16.0, 4.0)
## Landscape shows 13 world units vertically: half_h never drops below this.
const MIN_HALF_HEIGHT := 6.5
## In portrait half_h = 5.2 * h / w, which keeps about 10.4 world units of width.
const PORTRAIT_HALF_WIDTH := 5.2
## The prototype lerps its camera target at delta * 6 (view.ts updateCamera); here the same rate
## is applied as 1 - exp(-rate * dt), which is within 10% of it at 60 fps and does not drift with the frame rate.
const FOLLOW_RATE := 6.0

## What the rig follows. Null keeps the rig where it is, which is what a fixed shot wants.
@export var target: Node3D
@export var follow := true
## setZoom in the prototype: size /= zoom.
@export_range(0.25, 4.0, 0.05) var zoom := 1.0

## Design-unit height of the HUD's top bar. The rig frames its target in the part of the screen
## below it: the target sits half the bar lower than the middle of the view, so the bar does not
## cover the top of what the player is looking at. 0 frames on the middle, which is what a fixed
## shot and the title want. The world sets it from the HUD (`Hud.BAR_HEIGHT`).
@export var frame_top := 0.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	# Set the camera's local transform once, so a rig that rotates (the title orbit) carries
	# the camera with it instead of the camera fighting it with look_at every frame.
	camera.transform = Transform3D(Transform3D().looking_at(-OFFSET, Vector3.UP).basis, OFFSET)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 200.0
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.transform = Transform3D(Transform3D().looking_at(-SUN_OFFSET, Vector3.UP).basis, SUN_OFFSET)
	get_viewport().size_changed.connect(_apply_viewport)
	_apply_viewport()


## Shake: trauma 0..1, drained per second, shown as a screen-plane offset on the camera (not the
## rig, so the follow never fights it). Set from Balance by world.gd. Scaled by the one global
## switch, so with "reduce shake" on, trauma never builds.
var shake_decay := 1.8
var shake_reach := 0.35
var trauma := 0.0
var _shake_t := 0.0
var _shake_applied := Vector2.ZERO


func add_trauma(amount: float) -> void:
	trauma = minf(1.0, trauma + amount * Accessibility.shake_scale())


func _shake(delta: float) -> void:
	# add the shake on top of whatever offset the camera already carries (the title showcase
	# lowers the view with v_offset), and take exactly that back off
	var want := Vector2.ZERO
	if trauma > 0.0:
		trauma = maxf(0.0, trauma - shake_decay * delta)
		_shake_t += delta
		var amp: float = trauma * trauma * shake_reach
		want.x = amp * (sin(_shake_t * 47.0) + 0.5 * sin(_shake_t * 83.0 + 1.3)) / 1.5
		want.y = amp * (sin(_shake_t * 53.0 + 2.1) + 0.5 * sin(_shake_t * 71.0)) / 1.5
	if want != _shake_applied:
		camera.h_offset += want.x - _shake_applied.x
		camera.v_offset += want.y - _shake_applied.y
		_shake_applied = want


func _process(delta: float) -> void:
	_shake(delta)
	if follow and is_instance_valid(target):
		var want := Vector3(target.global_position.x, 0.0, target.global_position.z) + _frame_shift()
		# exponential, so the follow trails the same distance at 30 and 144 fps (camera-systems skill)
		global_position = global_position.lerp(want, 1.0 - exp(-FOLLOW_RATE * delta))


## The ground shift that puts the target half of `frame_top` below the middle of the view. The
## view is vertical: a screen distance up becomes a longer ground distance up the far diagonal,
## by one over the sine of the camera's elevation.
func _frame_shift() -> Vector3:
	if frame_top <= 0.0:
		return Vector3.ZERO
	var view_h: float = get_viewport().get_visible_rect().size.y
	if view_h <= 0.0:
		return Vector3.ZERO
	var screen_up: float = 0.5 * frame_top / view_h * camera.size
	var ground_up: float = screen_up / (OFFSET.y / OFFSET.length())
	var far := Vector3(-OFFSET.x, 0.0, -OFFSET.z).normalized()
	return far * ground_up


## Vertical world extent of the view for a viewport size. This is the prototype's resize().
static func size_for_viewport(viewport: Vector2) -> float:
	if viewport.x <= 0.0 or viewport.y <= 0.0:
		return 2.0 * MIN_HALF_HEIGHT
	return 2.0 * maxf(MIN_HALF_HEIGHT, PORTRAIT_HALF_WIDTH * viewport.y / viewport.x)


## Screen pixels to a world direction on the ground plane.
##
## screen_dir is the stick vector: x right, y down, magnitude 0 to 1. The result is the ground
## displacement whose on screen projection points the same way, with the input's magnitude
## kept, so pushing the stick half way walks at half speed.
##
## This is the exact inverse of the orthographic projection restricted to the ground plane, and
## it is the prototype's screenToWorld() generalised off its 45 degree yaw: the prototype
## divides the vertical by sin(elevation), rotates 45 degrees and renormalises, which is the
## same thing written with the two constants of its own camera. Taking the basis from the
## camera instead means the yaw and the elevation come along for free, so this keeps working if
## the title screen orbits the rig or a zoom changes the angle.
static func screen_to_world_dir(cam: Camera3D, screen_dir: Vector2) -> Vector3:
	var magnitude := screen_dir.length()
	if cam == null or magnitude < 1e-6:
		return Vector3.ZERO
	var basis := cam.global_transform.basis
	# screen x = dot(p, right) and screen up = dot(p, up), both with p on the ground plane.
	# right is already horizontal and unit; up is horizontal once flattened, but shorter than
	# unit by cos(elevation), and that is exactly the foreshortening being undone.
	var right := Vector3(basis.x.x, 0.0, basis.x.z)
	var up := Vector3(basis.y.x, 0.0, basis.y.z)
	var det := right.x * up.z - right.z * up.x
	if absf(det) < 1e-6:
		# camera looking straight down or straight along the ground: no usable ground frame
		return Vector3.ZERO
	var s := Vector2(screen_dir.x, -screen_dir.y)   # screen up positive
	var ground := Vector3((up.z * s.x - right.z * s.y) / det, 0.0, (right.x * s.y - up.x * s.x) / det)
	if ground.length_squared() < 1e-12:
		return Vector3.ZERO
	return ground.normalized() * minf(magnitude, 1.0)


func _apply_viewport() -> void:
	var vp := get_viewport().get_visible_rect().size
	camera.size = size_for_viewport(vp) / zoom_for_viewport(vp, zoom)


## The zoom the rig can actually use at a viewport size.
##
## `size_for_viewport` already keeps the design width on a portrait screen, and the zoom is
## applied on top of it, so a run zoom above 1 crops the view narrower than the design width:
## at 400x667 a zoom of 1.4 shows 7.4 world units of width where the clearing is 12.4 across,
## which is the whole board cut off on both sides. The zoom is therefore capped at the value
## that still shows the design width, so a portrait phone keeps the prototype's framing and a
## landscape window keeps the run zoom it asked for.
static func zoom_for_viewport(viewport: Vector2, requested: float) -> float:
	if viewport.x <= 0.0 or viewport.y <= 0.0:
		return requested
	var half_w: float = size_for_viewport(viewport) * 0.5 * viewport.x / viewport.y
	return minf(requested, half_w / PORTRAIT_HALF_WIDTH)
