class_name EnemyPool
extends Node3D
## Pooled enemy views, the on-screen cull, health bars and the death animation (T5.4, T5.5).
##
## Godot has no instanced skinned mesh, so an enemy is a pooled scene node. The prototype's
## rule is the one that makes that affordable: an enemy off screen is hidden and not
## animated. `sync` therefore does two different amounts of work per enemy, and `animated`
## counts the ones that got the expensive half, so the claim "off screen enemies cost no
## animation time" is a number the test can read.
##
## The view comes from `StandIns.enemy`, which is the real art scene when the model exists
## and a merged primitive stand-in until then. Either way the pool drives the same three
## things: the transform, the facing, and a bob on the `Body` child when the view has no
## `AnimationPlayer` of its own.
##
## Health bars are children of the pool, not of the view: a bar has to keep a constant screen
## size while a boss is scaled up, and scaling a parent would scale the bar with it. A bar is
## only shown while an enemy is damaged, which is what keeps an undamaged wave at two draw
## calls a character instead of four.

## Bar size in screen-relative units: the pool multiplies by the camera's orthographic size,
## so a bar is the same height on a 375 pixel wide phone and a 1280 pixel wide desktop.
const BAR_SCALE := 0.020
const BAR_WIDTH := 0.86
const BAR_HEIGHT := 0.13
## How long a corpse stays and sinks, and how many are allowed at once (the prototype caps
## its dying list at 40).
const DEATH_LIFE := 1.2
const MAX_DEATHS := 40
## The death beat, as ratios of the two times the game already owns: the corpse holds white
## and swells for one flash time, fades out of the flash for a second one, and spends the
## rest of DEATH_LIFE collapsing. The swell is the kill landing, the collapse is the release.
const DEATH_SWELL := 1.25
const DEATH_KNOCK := 0.35
## The white pop a hit lands with. The prototype clones a material per enemy to flash; the
## port plan (2.5, trap 5) forbids that, so the flash is four shared overlay materials and a
## quantized alpha. Four steps at `Balance.enemy_hit_flash` seconds (0.12) read as a smooth
## fade, and a flashing enemy costs one extra draw call per part only while it is lit.
const FLASH_STEPS := 4
const FLASH_ALPHA := 0.85
## The heal flash: the same four-step overlay as a hit, in a teal, driven by `EnemyState.healed`.
## A hit still wins when both are live, because damage is the urgent one and a heal landing
## during a hit is over before the eye sorts them out. Teal and not the palette's success green:
## the board is green grass and a mint wash on it is the weakest thing on the screen, while a
## body turning green reads as poison in every game a player has played. Teal separates from the
## grass, from the tan ring and from the red and blue units, and still reads as a heal beside
## the white hit pop.
const HEAL_COLOR := Color(0.247, 0.659, 0.549)
const HEAL_ALPHA := 0.62
## The heal set starts after the white set and the reduce-flashing tint set: index 0 is "no
## overlay", then four white, four tint, four heal, four low-strength heal.
const HEAL_BASE := FLASH_STEPS * 2
const HEAL_LOW_BASE := FLASH_STEPS * 3
## How far a burrowing enemy drops, in world units at scale 1, and how fast it gets there. A
## body under the board is the whole tell: it is why the tower is not shooting it.
const BURROW_SINK := 0.55
const SINK_RATE := 4.0
## How much a caster swells while its cast is live (`EnemyState.lunge`). It multiplies the hit
## squash rather than replacing it, so a mage that is hit mid-cast still reads as hit.
const LUNGE_POP := 0.10

## The on-screen cull. Tools only: the perf probe turns it off so the same frame can be
## measured with it on and off. Nothing in the shipped scene sets it.
@export var cull := true

var _defs: Dictionary = {}
var _cap := 120
## Views in use, by enemy id.
var _live: Dictionary = {}
## Free views by kind, so a wave of one kind does not rebuild its mesh.
var _free: Dictionary = {}
## Every view ever built, for the debug readout and the test.
var _created := 0
var _seen: Dictionary = {}
var _deaths: Array = []
var _death_free: Array = []
var _bar_back_material: StandardMaterial3D = null

## Counters the debug draw and the test read.
var on_screen := 0
var off_screen := 0
var animated := 0
var bars_shown := 0
## How long `EnemyState.hit` takes to decay, read from the balance data at setup, so the
## flash and the squash are normalized against the number the designer tunes.
var _flash_time := 0.12
## Index 0 is "no flash"; 1 to FLASH_STEPS are the shared overlays, weakest to strongest.
var _flash_materials: Array = [null]
## The reduce-flashing look: the same steps in a warm colour at `Balance.hit_tint_strength`,
## stored after the white ones (index FLASH_STEPS + step). It never rises above that alpha.
var _tint_strength := 0.3
## How long `EnemyState.healed` takes to decay, and how long a cast swell lasts, both read
## from the balance data at setup, so nothing here holds a balance number.
var _heal_time := 0.45
var _cast_time := 0.6
const TINT_COLOR := Color(1.0, 0.35, 0.28)


func setup(perf: Perf, defs: Dictionary, flash_time: float = 0.12, tint_strength: float = 0.3,
		cast_time: float = 0.6, heal_time: float = 0.45) -> void:
	_tint_strength = tint_strength
	_cap = maxi(1, perf.max_pooled_enemies if perf != null else 120)
	_defs = defs
	_flash_time = maxf(0.001, flash_time)
	_cast_time = maxf(0.001, cast_time)
	_heal_time = maxf(0.001, heal_time)
	_flash_materials = [null]
	for step in range(1, FLASH_STEPS + 1):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 1.0, 1.0, FLASH_ALPHA * float(step) / FLASH_STEPS)
		mat.disable_receive_shadows = true
		_flash_materials.append(mat)
	for step in range(1, FLASH_STEPS + 1):
		var tint := StandardMaterial3D.new()
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tint.albedo_color = Color(TINT_COLOR.r, TINT_COLOR.g, TINT_COLOR.b, _tint_strength * float(step) / FLASH_STEPS)
		tint.disable_receive_shadows = true
		_flash_materials.append(tint)
	for step in range(1, FLASH_STEPS + 1):
		var heal := StandardMaterial3D.new()
		heal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		heal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		heal.albedo_color = Color(HEAL_COLOR.r, HEAL_COLOR.g, HEAL_COLOR.b,
				HEAL_ALPHA * float(step) / FLASH_STEPS)
		heal.disable_receive_shadows = true
		_flash_materials.append(heal)
	# the reduce-flashing heal: the same green, never above the hit tint's strength
	for step in range(1, FLASH_STEPS + 1):
		var heal_low := StandardMaterial3D.new()
		heal_low.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		heal_low.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		heal_low.albedo_color = Color(HEAL_COLOR.r, HEAL_COLOR.g, HEAL_COLOR.b,
				_tint_strength * float(step) / FLASH_STEPS)
		heal_low.disable_receive_shadows = true
		_flash_materials.append(heal_low)
	_bar_back_material = StandardMaterial3D.new()
	_bar_back_material.albedo_color = Color(0.05, 0.05, 0.05, 0.75)
	_bar_back_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bar_back_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bar_back_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_bar_back_material.no_depth_test = true
	_bar_back_material.disable_receive_shadows = true


## Match the pool to the live enemies. One pass over the enemies, one over the live views.
func sync(enemies: Array, camera: Camera3D, t: float, delta: float = 0.0) -> void:
	on_screen = 0
	off_screen = 0
	animated = 0
	bars_shown = 0
	_seen.clear()
	var cam_size: float = camera.size if camera != null else 13.0
	var planes: Array[Plane] = camera.get_frustum() if camera != null else ([] as Array[Plane])
	var bar_scale: float = cam_size * BAR_SCALE
	for e in enemies:
		_seen[e.id] = true
		var view: Dictionary = _live.get(e.id, {})
		if view.is_empty():
			view = _acquire(e.kind, camera)
			if view.is_empty():
				continue
			view["id"] = e.id
			view["sink"] = 0.0
			_live[e.id] = view
		var node: Node3D = view["node"]
		var pos := Vector3(e.x, 0.0, e.y)
		# the boss is the same kind at the data's boss radius, so the stand-in scales with
		# the simulation's own number rather than with a second art constant
		var scale: float = 1.0
		var def: EnemyDef = _defs.get(e.kind)
		if def != null and def.radius > 0.0 and e.r > 0.0:
			scale = e.r / def.radius
		node.scale = Vector3.ONE * scale
		node.position = pos
		var on: bool = _on_screen(planes, pos, e.fly) if cull else true
		node.visible = on
		var bar: Dictionary = view["bar"]
		if not on:
			off_screen += 1
			(bar["root"] as Node3D).visible = false
			_set_flash(view, 0.0)
			continue
		on_screen += 1
		animated += 1
		# facing from the movement the simulation already made
		var dx: float = e.x - float(view["last_x"])
		var dy: float = e.y - float(view["last_y"])
		if dx * dx + dy * dy > 1e-6:
			node.rotation.y = atan2(dx, dy)
			view["moving"] = true
		else:
			view["moving"] = false
		view["last_x"] = e.x
		view["last_y"] = e.y
		# a real character swaps between its walk loop and its idle loop
		if node.has_method("set_moving"):
			node.set_moving(bool(view["moving"]))
		# the bob: the stand-in's animation. A real view has its own AnimationPlayer and the
		# pool leaves its pose alone.
		var body: Node3D = view["body"]
		var bob := 0.0
		if body != null and not view["has_clips"]:
			var phase: float = float(view["phase"])
			var amp: float = 0.07 if e.fly == 0.0 else 0.16
			bob = absf(sin(t * 9.0 + phase)) * amp
			body.rotation.x = (sin(t * 9.0 + phase) * 0.06) if view["moving"] else 0.0
		# burrowed: the body drops under the board until it surfaces. That is the whole tell
		# for a burrowing enemy, and it is why the tower that skips it is not a bug
		var sink_to: float = -BURROW_SINK * scale if e.submerged else 0.0
		var sink: float = move_toward(float(view["sink"]), sink_to, SINK_RATE * scale * delta)
		view["sink"] = sink
		if body != null:
			body.position.y = bob + sink
		# hit feedback: a white flash and a squash, both full strength the instant the hit
		# lands and decaying with the balance number (`hit * 4.0` peaked the squash at 0.48)
		var flash: float = clampf(e.hit / _flash_time, 0.0, 1.0) if e.hit > 0.0 else 0.0
		# the heal, and the cast that caused it: green overlay on whoever was healed, a swell
		# on the caster. Both numbers come from the simulation, neither is invented here
		var heal: float = clampf(e.healed / _heal_time, 0.0, 1.0) if e.healed > 0.0 else 0.0
		var lunge: float = clampf(e.lunge / _cast_time, 0.0, 1.0) if e.lunge > 0.0 else 0.0
		if body != null:
			var squash := Vector3.ONE
			if flash > 0.0:
				squash = Vector3(1.0 + 0.18 * flash, 1.0 - 0.14 * flash, 1.0 + 0.18 * flash)
			if lunge > 0.0:
				squash *= 1.0 + LUNGE_POP * lunge
			body.scale = squash
		_set_flash(view, flash, heal)
		# the bar, only while damaged
		var frac: float = 0.0 if e.max_hp <= 0.0 else clampf(e.hp / e.max_hp, 0.0, 1.0)
		# a burrowed body hides its bar too: a bar floating over bare ground gives the game away
		var show: bool = frac < 0.999 and not e.dead and not e.submerged
		(bar["root"] as Node3D).visible = show
		if show:
			bars_shown += 1
			var bar_root: Node3D = bar["root"]
			bar_root.position = Vector3(e.x, _bar_height(e, def) + 0.30, e.y)
			bar_root.scale = Vector3.ONE * bar_scale
			var fill: MeshInstance3D = bar["fill"]
			fill.scale = Vector3(maxf(frac, 0.001), 1.0, 1.0)
			fill.position.x = -(1.0 - frac) * BAR_WIDTH * 0.5
			var mat: StandardMaterial3D = bar["fill_material"]
			var colour := Color(0.35, 0.85, 0.30) if frac > 0.5 else (Color(0.95, 0.78, 0.25) if frac > 0.25 else Color(0.90, 0.30, 0.25))
			if mat.albedo_color != colour:
				mat.albedo_color = colour
	# anything the simulation no longer has goes back to the free list
	var stale: Array = []
	for id in _live:
		if not _seen.has(id):
			stale.append(id)
	for id in stale:
		_release(id)


## A short corpse: the view sinks and shrinks where the enemy died. Called from the world's
## event drain, so the simulation never sees it.
func spawn_death(kind: StringName, x: float, y: float, boss: bool, radius_scale: float = 1.0, push: Vector2 = Vector2.ZERO) -> void:
	var view: Dictionary
	if _death_free.is_empty():
		if _deaths.size() >= MAX_DEATHS:
			return
		view = _build_view(kind, null)
		if view.is_empty():
			return
	else:
		view = _death_free.pop_back()
	var node: Node3D = view["node"]
	node.visible = true
	node.position = Vector3(x, 0.0, y)
	node.scale = Vector3.ONE * radius_scale * (1.35 if boss else 1.0)
	view["age"] = 0.0
	view["life"] = DEATH_LIFE
	view["base"] = node.scale
	view["from"] = node.position
	view["push"] = Vector3(push.x, 0.0, push.y) * DEATH_KNOCK
	_set_flash(view, 1.0)
	_deaths.append(view)


func _process(delta: float) -> void:
	var write := 0
	for read in range(_deaths.size()):
		var view: Dictionary = _deaths[read]
		view["age"] = float(view["age"]) + delta
		var age: float = float(view["age"])
		var t: float = clampf(age / DEATH_LIFE, 0.0, 1.0)
		var node: Node3D = view["node"]
		var base: Vector3 = view["base"]
		# the white holds for one flash time, then fades over a second
		_set_flash(view, clampf(2.0 - age / _flash_time, 0.0, 1.0))
		var swell: float = clampf(age / _flash_time, 0.0, 1.0)
		var u: float = clampf((age - _flash_time) / maxf(0.001, DEATH_LIFE - _flash_time), 0.0, 1.0)
		var grow: float = 1.0 + (DEATH_SWELL - 1.0) * sin(swell * PI * 0.5)
		var collapse: float = (1.0 - u) * (1.0 - u)
		node.scale = Vector3(base.x * grow * collapse, base.y * grow * collapse * (1.0 - 0.5 * u), base.z * grow * collapse)
		# shoved away over the swell and the start of the collapse, easing to a stop
		var shove: float = 1.0 - (1.0 - minf(1.0, age / (_flash_time * 3.0))) * (1.0 - minf(1.0, age / (_flash_time * 3.0)))
		node.position = view["from"] + view["push"] * shove
		node.position.y = -0.5 * t * t
		if t >= 1.0:
			node.visible = false
			_set_flash(view, 0.0)
			_death_free.append(view)
		else:
			_deaths[write] = view
			write += 1
	_deaths.resize(write)


## Views the pool has built. It only grows when a new kind arrives, never per wave.
func created_count() -> int:
	return _created


func live_count() -> int:
	return _live.size()


func death_count() -> int:
	return _deaths.size()


func _acquire(kind: StringName, camera: Camera3D) -> Dictionary:
	var free_list: Array = _free.get(kind, [])
	if not free_list.is_empty():
		return free_list.pop_back()
	if _live.size() >= _cap:
		return {}
	return _build_view(kind, camera)


## A view is a Node3D with a `Body` child and a separate bar. The body is whatever the
## factory returned: a `MeshInstance3D` for a stand-in, or a whole art scene.
func _build_view(kind: StringName, camera: Camera3D) -> Dictionary:
	var def: EnemyDef = _defs.get(kind)
	var node: Node3D = StandIns.enemy(def)
	add_child(node)
	var body: Node3D = node.get_node_or_null("Body") as Node3D
	var has_clips: bool = node.find_child("AnimationPlayer", true, false) != null
	if body == null:
		body = node
	var bar := _build_bar()
	add_child(bar["root"])
	_created += 1
	return {
		"node": node,
		"kind": kind,
		"body": body,
		"bar": bar,
		"meshes": _collect_meshes(node),
		"flash": 0,
		"sink": 0.0,
		"has_clips": has_clips,
		"phase": float(_created) * 0.7,
		"last_x": 0.0,
		"last_y": 0.0,
		"moving": false,
		"id": -1,
		"age": 0.0,
		"life": 0.0,
	}


## Every mesh under the view, once at build: the flash paints these, not the root, so a
## merged character is lit in one assignment per part and a stand-in in one.
static func _collect_meshes(node: Node) -> Array:
	var out: Array = []
	_collect_meshes_into(node, out)
	return out


static func _collect_meshes_into(node: Node, out: Array) -> void:
	if node is GeometryInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect_meshes_into(child, out)


## Paint or clear the white pop. The step count is the write guard: a decaying flash crosses
## four materials in 0.12 s, so the per frame cost is zero except on the frames it changes.
func _set_flash(view: Dictionary, flash: float, heal: float = 0.0) -> void:
	# reduce flashing: the white pop never lights, a low-strength tint takes its place, and a
	# heal shows at that same low strength instead of the full green
	var tint: bool = Accessibility.flash_scale() <= 0.0
	var step: int = mini(int(ceil(flash * FLASH_STEPS)), FLASH_STEPS) if flash > 0.0 else 0
	if step > 0:
		if tint:
			step += FLASH_STEPS
	else:
		step = mini(int(ceil(heal * FLASH_STEPS)), FLASH_STEPS) if heal > 0.0 else 0
		if step > 0:
			step += HEAL_LOW_BASE if tint else HEAL_BASE
	if int(view["flash"]) == step:
		return
	view["flash"] = step
	for mesh: GeometryInstance3D in view["meshes"]:
		mesh.material_overlay = _flash_materials[step]


func _build_bar() -> Dictionary:
	var root := Node3D.new()
	root.name = "Bar"
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	back.mesh = quad
	back.material_override = _bar_back_material
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(back)
	var fill := MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(BAR_WIDTH, BAR_HEIGHT * 0.72)
	fill.mesh = fill_quad
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.85, 0.30)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = true
	mat.disable_receive_shadows = true
	fill.material_override = mat
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.position = Vector3(0.0, 0.0, 0.01)
	root.add_child(fill)
	root.visible = false
	return {"root": root, "fill": fill, "fill_material": mat}


func _release(id: int) -> void:
	var view: Dictionary = _live.get(id, {})
	if view.is_empty():
		return
	_live.erase(id)
	var node: Node3D = view["node"]
	node.visible = false
	_set_flash(view, 0.0)
	(view["bar"]["root"] as Node3D).visible = false
	# the kind lives on the view, so the free list stays per kind and a wave of one kind
	# never rebuilds a mesh
	var list: Array = _free.get(view["kind"], [])
	list.append(view)
	_free[view["kind"]] = list


## On screen means inside the camera's frustum, tested at the enemy's feet and at its head so
## a tall boss standing just above the top edge is not culled while its body is visible.
##
## The planes are fetched once per `sync` and passed in: `Camera3D.is_position_in_frustum`
## rebuilds all six of them from the projection on every call, and that costs more per enemy
## than the animation this cull exists to skip.
static func _on_screen(planes: Array[Plane], pos: Vector3, fly: float) -> bool:
	if planes.is_empty():
		return true
	return _point_in(planes, pos + Vector3(0.0, 0.4 + fly, 0.0)) \
		or _point_in(planes, pos + Vector3(0.0, 1.6 + fly, 0.0))


## Godot's frustum planes face outward, so a point is inside only while it is over none.
static func _point_in(planes: Array[Plane], point: Vector3) -> bool:
	for p in planes:
		if p.is_point_over(point):
			return false
	return true


static func _bar_height(e, def: EnemyDef) -> float:
	var r: float = def.radius if def != null and def.radius > 0.0 else 0.3
	var scale: float = e.r / r if r > 0.0 and e.r > 0.0 else 1.0
	return r * 3.6 * scale + e.fly
