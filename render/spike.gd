## M0 spike harness: the smallest scene that proves E1.
##
## Camera rig, one unit, the touch stick, and a one-unit world grid so the framing can be
## measured off a screenshot instead of eyeballed. Nothing here survives E2: it holds a
## position and a speed, which is exactly what the simulation owns from then on, and
## render/world.gd replaces this file.
extends Node3D

## The prototype's PLAYER.speed, tiles per second (config.ts).
const SPEED := 4.4
## Grid extent either side of the origin, in world units.
const GRID_HALF := 20
const GRID_COLOR := Color(0.0, 0.0, 0.0, 0.14)
const GRID_AXIS_COLOR := Color(1.0, 0.35, 0.2, 0.55)

## The debug readout is a Label, and setting Label.text re-shapes the text and redraws the
## canvas item. Rebuilding the string every frame cost 5.25 us of script time against 0.30 us
## without it, about 0.3 ms of a 16.6 ms frame for a debug overlay (docs/PERF.md). Ten times a
## second still reads as live while a thumb is on the stick. Debug only, but the scene is committed and can be run, so its words are rows of
## `data/i18n/strings.csv` like every other string on a screen.
const READOUT_HZ := 10.0

@export var show_debug := true

@onready var rig: CameraRig = $CameraRig
@onready var unit: UnitView = $Units/Character
@onready var stick: TouchStick = $HUD/TouchStick

var _dir := Vector2.ZERO
var _world_dir := Vector3.ZERO
var _readout: Label
var _readout_wait := 0.0


func _ready() -> void:
	rig.target = unit
	stick.moved.connect(_on_stick_moved)
	stick.released.connect(_on_stick_released)
	_build_grid()
	if show_debug:
		_build_readout()


func _physics_process(delta: float) -> void:
	if _dir == Vector2.ZERO:
		unit.set_moving(false)
		_world_dir = Vector3.ZERO
		return
	_world_dir = CameraRig.screen_to_world_dir(rig.camera, _dir)
	if _world_dir.length_squared() < 1e-6:
		unit.set_moving(false)
		return
	unit.global_position += _world_dir * SPEED * delta
	unit.global_position.y = 0.0
	unit.face_towards_smooth(unit.global_position + _world_dir, delta)
	unit.set_moving(true)


func _process(delta: float) -> void:
	if _readout == null:
		return
	_readout_wait += delta
	if _readout_wait < 1.0 / READOUT_HZ:
		return
	_readout_wait = 0.0
	_readout.text = _readout_text()


## The two lines of the readout, from `data/i18n/strings.csv` like every other word on a
## screen (agents.md 5). This harness is a committed scene that can be run, so its text is
## rows in the table rather than a literal.
func _readout_text() -> String:
	var viewport := get_viewport().get_visible_rect().size
	var px_per_unit := viewport.y / rig.camera.size
	var lines := PackedStringArray([
		TranslationServer.translate("spike.readout.viewport").format({
			"w": int(viewport.x),
			"h": int(viewport.y),
			"ortho": "%.2f" % rig.camera.size,
			"px": "%.1f" % px_per_unit,
		}),
		TranslationServer.translate("spike.readout.unit").format({
			"x": "%.2f" % unit.global_position.x,
			"y": "%.2f" % unit.global_position.z,
			"sx": "%.2f" % _dir.x,
			"sy": "%.2f" % _dir.y,
			"wx": "%.2f" % _world_dir.x,
			"wy": "%.2f" % _world_dir.z,
		}),
	])
	return "\n".join(lines)


func _on_stick_moved(dir: Vector2) -> void:
	_dir = dir


func _on_stick_released() -> void:
	_dir = Vector2.ZERO


## One line per world unit, plus a brighter pair on the axes. Unshaded and slightly above the
## ground so it never z-fights, and it is the ruler the screenshots are measured against.
func _build_grid() -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for i in range(-GRID_HALF, GRID_HALF + 1):
		var color := GRID_AXIS_COLOR if i == 0 else GRID_COLOR
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(Vector3(i, 0.02, -GRID_HALF))
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(Vector3(i, 0.02, GRID_HALF))
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(Vector3(-GRID_HALF, 0.02, i))
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(Vector3(GRID_HALF, 0.02, i))
	mesh.surface_end()
	var grid := MeshInstance3D.new()
	grid.name = "Grid"
	grid.mesh = mesh
	grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grid)


func _build_readout() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Readout"
	add_child(layer)
	_readout = Label.new()
	_readout.position = Vector2(14.0, 10.0)
	_readout.add_theme_font_size_override("font_size", 14)
	_readout.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.92))
	_readout.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	_readout.add_theme_constant_override("outline_size", 4)
	layer.add_child(_readout)
