class_name DebugDraw
extends Node3D
## The debug overlay T5.1 and T5.6 are measured with: the forest's sectors, which of them the
## camera kept, the enemy cull, and a 10 Hz readout of draw calls and frame time.
##
## The readout is a `Label` at 10 Hz, not per frame: rebuilding a formatted string and setting
## `Label.text` every frame cost 5.25 us against 0.30 us in the E1 spike, and a text reshape
## on top of it (docs/PERF.md 5.2). The lines are rebuilt at the same 10 Hz for the same
## reason. It sits on the shipped `scenes/world.tscn` and is drawn whenever `enabled` is on, which
## is only in a debug build: a release export starts with it off so a player never sees it. Its
## words are still rows of `data/i18n/strings.csv`, because a debug build is a screen too.

const READOUT_HZ := 10.0

@export var enabled := OS.is_debug_build()

var scenery: Scenery = null
var pool: EnemyPool = null
var labels: LabelLayer = null
var coins: Coins = null
## The rig the readout reports the camera from, so zoom and framing are in the same line.
var rig: CameraRig = null

var _lines: MeshInstance3D = null
var _label: Label = null
var _wait := 0.0
## What the last redraw saw, so the test can read it without parsing the label.
var last_visible_sectors: Array = []
var last_draw_calls := 0
var last_frame_ms := 0.0


func _ready() -> void:
	if not enabled:
		return
	_lines = MeshInstance3D.new()
	_lines.name = "SectorLines"
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	_lines.material_override = mat
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lines)
	var layer := CanvasLayer.new()
	layer.name = "Readout"
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(14.0, 10.0)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.92))
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)


func _process(delta: float) -> void:
	if not enabled or _label == null:
		return
	_wait += delta
	if _wait < 1.0 / READOUT_HZ:
		return
	_wait = 0.0
	var camera: Camera3D = rig.camera if rig != null else null
	last_visible_sectors = scenery.visible_sectors(camera) if scenery != null else []
	last_draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	last_frame_ms = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_label.text = _readout(camera)
	_redraw_lines()


## The six lines of the readout, each one a row of `data/i18n/strings.csv`: the words live in
## the table and this supplies only the numbers, because the overlay is drawn on the shipped
## scene and a literal here is a literal a player can read (agents.md 1.2, 5). It translates
## through `TranslationServer` rather than `Loc`, because `render/` may not import `ui/`
## (agents.md 3), and `render/labels.gd` reads its one key the same way.
func _readout(camera: Camera3D) -> String:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var sectors: int = scenery.sector_count() if scenery != null else 0
	var lines := PackedStringArray([
		TranslationServer.translate("debug.readout.frame").format({
			"draws": last_draw_calls,
			"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
			"fps": int(Performance.get_monitor(Performance.TIME_FPS)),
		}),
		TranslationServer.translate("debug.readout.viewport").format({
			"w": int(view.x),
			"h": int(view.y),
			"ortho": "%.2f" % (camera.size if camera != null else 0.0),
		}),
		TranslationServer.translate("debug.readout.labels").format({
			"shown": labels.visible_count if labels != null else 0,
			"writes": labels.writes_this_frame if labels != null else 0,
			"max": LabelLayer.MAX_WRITES_PER_FRAME,
		}),
		TranslationServer.translate("debug.readout.enemies").format({
			"on": pool.on_screen if pool != null else 0,
			"off": pool.off_screen if pool != null else 0,
			"bars": pool.bars_shown if pool != null else 0,
			"pooled": pool.created_count() if pool != null else 0,
		}),
		TranslationServer.translate("debug.readout.forest").format({
			"sectors": sectors,
			"visible": last_visible_sectors.size(),
			"meshes": scenery.mesh_node_count() if scenery != null else 0,
		}),
		TranslationServer.translate("debug.readout.coins").format({
			"coins": coins.drawn if coins != null else 0,
		}),
	])
	return "\n".join(lines)


## Sector boundaries and the boxes the engine culls: red for a sector behind the camera, green
## for one it kept. This is the picture T5.1's "culls per sector in the debug draw" asks for.
func _redraw_lines() -> void:
	if _lines == null or scenery == null or scenery.sector_count() == 0:
		return
	var mesh := ImmediateMesh.new()
	var mat: StandardMaterial3D = _lines.material_override
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for i in range(scenery.sector_count()):
		var box := scenery.sector_box(i)
		var visible := last_visible_sectors.has(i)
		var colour := Color(0.30, 1.0, 0.40, 0.85) if visible else Color(1.0, 0.25, 0.20, 0.60)
		_add_box(mesh, box, colour)
		var centre := scenery.sector_centre(i)
		mesh.surface_set_color(colour)
		mesh.surface_add_vertex(Vector3(centre.x, 0.06, centre.y))
		mesh.surface_set_color(colour)
		mesh.surface_add_vertex(Vector3(centre.x, 4.0, centre.y))
	mesh.surface_end()
	_lines.mesh = mesh


func _add_box(mesh: ImmediateMesh, box: AABB, colour: Color) -> void:
	if box.size == Vector3.ZERO:
		return
	var p := box.position
	var s := box.size
	var corners: Array = [
		Vector3(p.x, 0.06, p.z), Vector3(p.x + s.x, 0.06, p.z),
		Vector3(p.x + s.x, 0.06, p.z + s.z), Vector3(p.x, 0.06, p.z + s.z),
	]
	for i in range(4):
		mesh.surface_set_color(colour)
		mesh.surface_add_vertex(corners[i])
		mesh.surface_set_color(colour)
		mesh.surface_add_vertex(corners[(i + 1) % 4])
