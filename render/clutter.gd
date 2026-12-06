class_name Clutter
extends Node3D
## The ground's dressing: grass tufts, flowers and mushrooms.
##
## The prototype scatters these in its renderer (`buildWorld` in view.ts), not through its
## simulation, because they are dressing: nothing collides with them, nothing walks round them
## and no run reads them. This is the same layer for the same reason. The props the simulation
## does own (trees, rocks, stumps, logs) are drawn by `Scenery` and stay where the run put them.
##
## The scatter starts outside the clearing, which is what makes the clearing read as a clearing:
## a bare dirt disc with nothing round it looks like a hole in a lawn, and that is exactly what
## the board looked like before this layer existed.
##
## One MultiMesh per model, so the 2700 blades are one draw call rather than 2700. Nothing here
## casts a shadow; the blades receive one so they sit in the trees' shade instead of floating
## over it.

## The prototype's counts, cut back on purpose: 700 tufts of three blades at 0.18 high, 240
## flowers, 40 mushrooms, and the four greens darkened, which is about half the screen coverage
## the first pass had. At the prototype's full size ours read as objects lying on the grass
## rather than as texture in it. Its 70 bushes
## are left out: at this camera distance the Nature Kit bush reads as a flat pale star, and a
## flat star among the grass looks like a bug rather than a plant. That is a model question for
## the art side, not something to fix by scaling it again.
const TUFTS := 700
const BLADES_PER_TUFT := 3
const BLADE_HEIGHT := 0.18
const BLADE_RADIUS := 0.040
const FLOWERS := 240
const MUSHROOMS := 40
## The scatter ring, measured out from the clearing edge and the play radius in world units, so
## the dressing starts where the dirt ends and stops where the forest begins.
const RING_IN := 0.6
const RING_OUT := 2.0
## The prototype's four greens (view.ts grassColors).
const BLADE_COLOURS: Array[Color] = [
	Color("3f7532"), Color("5c9a47"), Color("356a2b"), Color("679f4e"),
]
const BLADE_SCALE := Vector2(0.7, 1.3)
const FLOWER_MODELS: Array[StringName] = [&"flower_redA", &"flower_yellowA"]
const FLOWER_SCALE := Vector2(0.9, 1.3)
const MUSHROOM_MODELS: Array[StringName] = [&"mushroom_red"]
const MUSHROOM_SCALE := Vector2(0.9, 1.4)

const TAU := 6.283185307179586


## Scatter the dressing round the board. `seed_value` is the run's own seed, so a seed gives the
## same field every time and a screenshot of one run can be reproduced from the seed alone.
func build(bal: Balance, seed_value: int) -> void:
	for child in get_children():
		child.queue_free()
	if bal == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var centre := Vector2(bal.base_x, bal.base_y)
	var r0: float = bal.world_clearing_radius + RING_IN
	var r1: float = bal.world_play_radius + RING_OUT
	_blades(rng, centre, r0, r1)
	# the prototype scatters each kind over its own ring: flowers closest in, mushrooms and
	# bushes a little further out, which is what keeps the clearing's edge soft instead of banded
	_scatter(rng, centre, r0, r1 - 0.5, FLOWER_MODELS, FLOWERS, FLOWER_SCALE)
	_scatter(rng, centre, r0 + 1.4, r1 + 1.0, MUSHROOM_MODELS, MUSHROOMS, MUSHROOM_SCALE)


## A tuft is three cones leaning off a shared point: one MultiMesh holds every blade in the
## field, with the four greens as instance colours so the field is not one flat green.
func _blades(rng: RandomNumberGenerator, centre: Vector2, r0: float, r1: float) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = BLADE_RADIUS
	cone.height = BLADE_HEIGHT
	cone.radial_segments = 3
	cone.rings = 1
	# the four greens arrive as instance colours, which a material only reads when it is told to
	var blade_material := StandardMaterial3D.new()
	blade_material.vertex_color_use_as_albedo = true
	blade_material.roughness = 1.0
	cone.material = blade_material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cone
	mm.instance_count = TUFTS * BLADES_PER_TUFT
	var index := 0
	for n in range(TUFTS):
		var at := _ring_point(rng, centre, r0, r1)
		var colour: Color = BLADE_COLOURS[rng.randi_range(0, BLADE_COLOURS.size() - 1)]
		for k in range(BLADES_PER_TUFT):
			var offset := Vector2(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.07, 0.07))
			var basis := Basis.from_euler(Vector3(
					rng.randf_range(-0.3, 0.3),
					rng.randf() * TAU,
					rng.randf_range(-0.3, 0.3)))
			var scale_by: float = rng.randf_range(BLADE_SCALE.x, BLADE_SCALE.y)
			# the cone's own origin is its centre, so lift it half its height to stand it on the ground
			var pos := Vector3(at.x + offset.x, BLADE_HEIGHT * 0.5 * scale_by, at.y + offset.y)
			mm.set_instance_transform(index, Transform3D(basis.scaled(Vector3.ONE * scale_by), pos))
			mm.set_instance_color(index, colour)
			index += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Blades"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## One MultiMesh per model, spots dealt round the models the way the prototype's `scatter` deals
## them, so a kind with two models alternates instead of clustering.
func _scatter(rng: RandomNumberGenerator, centre: Vector2, r0: float, r1: float,
		models: Array[StringName], count: int, scale_range: Vector2) -> void:
	var groups: Array = []
	for i in range(models.size()):
		groups.append([])
	for n in range(count):
		var at := _ring_point(rng, centre, r0, r1)
		var scale_by: float = rng.randf_range(scale_range.x, scale_range.y)
		var yaw: float = rng.randf() * TAU
		(groups[n % models.size()] as Array).append(
				Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale_by),
						Vector3(at.x, 0.0, at.y)))
	for i in range(models.size()):
		var rows: Array = groups[i]
		if rows.is_empty():
			continue
		var mesh := StandIns.prop_mesh(0, models[i])
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = rows.size()
		for k in range(rows.size()):
			mm.set_instance_transform(k, rows[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Scatter_%s" % models[i]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


## A random point in the ring between r0 and r1, area-weighted so the field is even rather than
## bunched at the inner edge.
func _ring_point(rng: RandomNumberGenerator, centre: Vector2, r0: float, r1: float) -> Vector2:
	var angle := rng.randf() * TAU
	var r: float = sqrt(r0 * r0 + rng.randf() * (r1 * r1 - r0 * r0))
	return centre + Vector2(cos(angle), sin(angle)) * r
