extends SceneTree
## Proves E5's render layer against a real `SimState`: the board is at the data's positions,
## the forest is bucketed into sectors that contain their own props, the enemy pool culls and
## reuses, the labels write on change and within a budget, and a tower or castle level swap is
## a different mesh.
##
##   godot --headless --script tests/test_world.gd
##
## Nothing here needs a GPU: the nodes exist, the transforms are set, the counters are real.
## The pixels are in tools/world_shot.gd.
##
## Exit: 0 pass, 1 failure.

const WORLD := preload("res://scenes/world.tscn")
const Stand = preload("res://render/stand_ins.gd")
const Merge = preload("res://render/merge_static.gd")

var failures := 0
var checks := 0
var world: Node = null
var st: SimState = null


func _initialize() -> void:
	st = Sim.create(7)
	world = WORLD.instantiate()
	world.autostart = false
	world.showcase_on_boot = false
	world.show_debug = false
	get_root().add_child(world)
	world.attach(st)
	# the test drives the frame itself, so the engine's own tick cannot race the checks
	world.set_process(false)
	world.set_physics_process(false)


func _process(_delta: float) -> bool:
	# one frame first: CameraRig builds its Camera3D in _ready, and every cull check needs it
	_run()
	return true


func _run() -> void:
	# the camera rig follows the player by lerping; a test that runs one frame has to stop the
	# follow and place it, or the rig is still on its way from the origin
	world.rig.follow = false
	world.rig.global_position = Vector3(st.player.x, 0.0, st.player.y)
	_check_ground()
	_check_pads()
	_check_scenery()
	_check_pool()
	_check_labels()
	_check_tower_levels()
	_check_castle()
	_check_coins()
	_check_readout()
	_check_readout_gate()
	_finish()


# =====================================================================================

func _check_ground() -> void:
	var ground: Node = world.board.get_node_or_null("Ground")
	_check(ground != null, "the board has ground")
	if ground == null:
		return
	_check(ground.get_child_count() == 4, "the ground is four discs (forest, meadow, dirt, clearing), not %d" % ground.get_child_count())
	_check(ground.position.distance_to(Vector3(st.bal.base_x, 0.0, st.bal.base_y)) < 0.001, "the ground is centred on the castle")


func _check_pads() -> void:
	_check(world._pads.size() == st.pads.size(), "every pad has a node (%d of %d)" % [world._pads.size(), st.pads.size()])
	var placed := true
	for pad in st.pads:
		var entry: Dictionary = world._pads.get(pad.id, {})
		if entry.is_empty():
			placed = false
			continue
		var node: Node3D = entry["node"]
		if node.position.distance_to(Vector3(pad.x, 0.0, pad.y)) > 0.001:
			placed = false
	_check(placed, "every pad node sits at its data position")
	var visible := 0
	for pad in st.pads:
		if (world._pads[pad.id]["node"] as Node3D).visible:
			visible += 1
	var unlocked := 0
	for pad in st.pads:
		if pad.active:
			unlocked += 1
	_check(visible == unlocked, "a pad is drawn only once it is unlocked (%d drawn, %d unlocked)" % [visible, unlocked])


func _check_scenery() -> void:
	var scenery: Scenery = world.scenery
	_check(scenery.instance_count() == st.props.size(), "every prop is instanced once (%d of %d)" % [scenery.instance_count(), st.props.size()])
	_check(scenery.sector_count() == st.bal.perf.scenery_sectors, "the forest uses the sector count from Perf")
	_check(scenery.mesh_node_count() <= scenery.sector_count() * scenery.species_count(), "at most one MultiMesh per species per sector (%d nodes)" % scenery.mesh_node_count())
	# every prop's position is inside the sector box it was bucketed into
	var contained := true
	for prop in st.props:
		var angle := atan2(prop.y - st.bal.base_y, prop.x - st.bal.base_x)
		var sector: int = int(floor((angle + PI) / (PI * 2.0) * float(scenery.sector_count()))) % scenery.sector_count()
		var box: AABB = scenery.sector_box(sector)
		var p := Vector3(prop.x, 0.0, prop.y)
		if not box.has_point(p) and not _near_box(box, p):
			contained = false
	_check(contained, "every prop is inside the sector box it was bucketed into")
	# the frustum test drops sectors: stand at the meadow edge looking into the forest ring
	var camera: Camera3D = world.rig.camera
	world.rig.global_position = Vector3(st.bal.base_x, 0.0, st.bal.base_y + 10.0)
	var visible: Array = scenery.visible_sectors(camera)
	_check(visible.size() > 0 and visible.size() < scenery.sector_count(), "the camera sees some sectors and not all (%d of %d)" % [visible.size(), scenery.sector_count()])
	world.rig.global_position = Vector3(st.player.x, 0.0, st.player.y)


func _near_box(box: AABB, p: Vector3) -> bool:
	var grown := box.grow(0.001)
	return grown.has_point(p)


func _check_pool() -> void:
	var pool: EnemyPool = world.enemies
	var camera: Camera3D = world.rig.camera
	# 90 enemies in front of the camera: the frame T5.4 is about
	_spawn(90, true)
	world._process(1.0 / 60.0)
	_check(pool.on_screen + pool.off_screen == 90, "every enemy is either on screen or culled (%d + %d)" % [pool.on_screen, pool.off_screen])
	_check(pool.on_screen >= 60, "at least 60 of 90 are on screen (%d)" % pool.on_screen)
	_check(pool.animated == pool.on_screen, "only on screen enemies animate (%d animated, %d on screen)" % [pool.animated, pool.on_screen])
	_check(pool.created_count() <= st.bal.perf.max_pooled_enemies, "the pool respects Perf.max_pooled_enemies")
	# every view of a culled enemy is hidden
	var hidden := true
	var planes := camera.get_frustum()
	for id in pool._live:
		var view: Dictionary = pool._live[id]
		var e: SimState.EnemyState = _enemy_by_id(id)
		if e == null:
			continue
		if not EnemyPool._on_screen(planes, Vector3(e.x, 0.0, e.y), e.fly) and (view["node"] as Node3D).visible:
			hidden = false
	_check(hidden, "a culled enemy's node is not visible")
	# everything off screen: no animation work at all
	for e in st.enemies:
		e.x += 200.0
	world._process(1.0 / 60.0)
	_check(pool.on_screen == 0, "nothing is on screen 200 tiles away (%d)" % pool.on_screen)
	_check(pool.animated == 0, "off screen enemies cost no animation (%d animated)" % pool.animated)
	# the cull's own test agrees with the engine's, which is the one the renderer applies
	var agree := true
	for e in st.enemies:
		var pos := Vector3(e.x - 200.0, 0.0, e.y)
		var mine: bool = EnemyPool._on_screen(planes, pos, e.fly)
		var engine := camera.is_position_in_frustum(pos + Vector3(0.0, 0.4 + e.fly, 0.0)) \
			or camera.is_position_in_frustum(pos + Vector3(0.0, 1.6 + e.fly, 0.0))
		if mine != engine:
			agree = false
	_check(agree, "the pooled cull agrees with Camera3D.is_position_in_frustum on every enemy")
	# the pool is a pool: a second wave reuses the first wave's views
	var built := pool.created_count()
	_release_all()
	world._process(1.0 / 60.0)
	_spawn(90, true)
	world._process(1.0 / 60.0)
	_check(pool.created_count() == built, "a second wave builds no new views (%d then %d)" % [built, pool.created_count()])
	# a death leaves a corpse that the pool owns, not the simulation
	pool.spawn_death(&"warrior", st.bal.base_x, st.bal.base_y, false, 1.0)
	_check(pool.death_count() == 1, "an enemy death puts one corpse in the pool")
	_check_death_beat(pool, st)
	_check_float_pop()
	_check_frame_drop()
	_release_all()
	world._process(1.0 / 60.0)
	_check_hit_flash()
	_check_steering_and_props()


## The world is wired to the real stick in the real scene, so a drag steers the hero (the stick
## once moved into the HUD's screen layer and the world kept looking for it at the old path, so
## no hero walked on any platform), and the hero holds its weapons in its hands.
func _check_steering_and_props() -> void:
	var stick := world.stick() as TouchStick
	_check(stick != null, "the world finds the touch stick in the scene")
	if stick == null:
		return
	stick.moved.emit(Vector2(1.0, 0.0))
	_check(world._dir == Vector2(1.0, 0.0), "a stick vector reaches the world's steering")
	stick.released.emit()
	_check(world._dir == Vector2.ZERO, "releasing the stick stops the hero")
	# keyboard: arrows and WASD steer through the same stick path, and letting go stops the hero.
	# The scene boots with the title up (a screen over the board), so it is cleared for the check
	# and a covered board is checked to ignore keys.
	var was_modal := UiState.modal_open
	UiState.modal_open = true
	_key(KEY_D, true)
	stick._apply_keys()
	_check(world._dir == Vector2.ZERO, "a screen over the board ignores the keyboard")
	UiState.modal_open = false
	stick._apply_keys()
	_check(world._dir == Vector2(1.0, 0.0), "D steers right")
	_key(KEY_W, true)
	stick._apply_keys()
	_check(world._dir.is_equal_approx(Vector2(1.0, -1.0).normalized()), "D and W steer up and right at unit length")
	_key(KEY_D, false)
	_key(KEY_W, false)
	_key(KEY_LEFT, true)
	stick._apply_keys()
	_check(world._dir == Vector2(-1.0, 0.0), "the left arrow steers left")
	_key(KEY_LEFT, false)
	stick._apply_keys()
	_check(world._dir == Vector2.ZERO, "releasing the keys stops the hero")
	UiState.modal_open = was_modal
	var hands := 0
	for holder in world._player.find_children("*", "BoneAttachment3D", true, false):
		if holder.get_child_count() > 0:
			hands += 1
	_check(hands == 2, "the hero holds two weapons in its hands (%d)" % hands)


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _check_hit_flash() -> void:
	var pool: EnemyPool = world.enemies
	_spawn(90, true)
	world._process(1.0 / 60.0)
	# a hit lights the enemy white: one shared overlay per part, at full strength
	var target: SimState.EnemyState = null
	for e in st.enemies:
		var view: Dictionary = pool._live.get(e.id, {})
		if not view.is_empty() and (view["node"] as Node3D).visible:
			target = e
			break
	_check(target != null, "an on screen enemy exists to flash")
	if target == null:
		return
	target.hit = st.bal.enemy_hit_flash
	world._process(1.0 / 60.0)
	var view: Dictionary = pool._live[target.id]
	var lit: int = 0
	for mesh: GeometryInstance3D in view["meshes"]:
		if mesh.material_overlay != null:
			lit += 1
	_check(lit == view["meshes"].size() and lit > 0, "a hit flashes every part of the enemy (%d of %d)" % [lit, view["meshes"].size()])
	# the flash clears when the hit has decayed, and a released view carries none into reuse
	target.hit = 0.0
	world._process(1.0 / 60.0)
	var cleared: int = 0
	for mesh: GeometryInstance3D in view["meshes"]:
		if mesh.material_overlay == null:
			cleared += 1
	_check(cleared == view["meshes"].size(), "the flash clears when the hit decays")
	# reduce flashing: the pop becomes a tint, never the white overlay, and never stronger than the data
	Accessibility.flashing_on = false
	target.hit = st.bal.enemy_hit_flash
	world._process(1.0 / 60.0)
	var mat := (view["meshes"][0] as GeometryInstance3D).material_overlay as StandardMaterial3D
	_check(mat != null and mat.albedo_color.a <= st.bal.hit_tint_strength + 0.001 and mat.albedo_color.g < 0.9, "with flashing off a hit shows the tint, not white")
	target.hit = 0.0
	world._process(1.0 / 60.0)
	Accessibility.flashing_on = true
	# shake: trauma from a castle hit moves the view, drains to rest, and never builds with shake off
	var rig: CameraRig = world.rig
	st.events.append({"type": &"base_hit"})
	world._drain_events()
	_check(rig.trauma > 0.0, "a castle hit adds trauma")
	var rest := Vector2(rig.camera.h_offset, rig.camera.v_offset)
	rig._shake(0.05)
	_check(Vector2(rig.camera.h_offset, rig.camera.v_offset) != rest, "trauma moves the view")
	rig._shake(10.0)
	rig._shake(0.0)
	_check(Vector2(rig.camera.h_offset, rig.camera.v_offset).is_equal_approx(rest), "the view returns to the offset it had")
	Accessibility.shake_on = false
	st.events.append({"type": &"base_hit"})
	world._drain_events()
	_check(rig.trauma == 0.0, "with shake off no trauma builds")
	Accessibility.shake_on = true
	_release_all()
	world._process(1.0 / 60.0)


func _check_labels() -> void:
	var labels: LabelLayer = world.labels
	_check(labels.writes_this_frame <= LabelLayer.MAX_WRITES_PER_FRAME, "the label layer wrote at most its budget (%d)" % labels.writes_this_frame)
	# every pooled label is a billboard, fixed size and drawn over the world
	var flags := true
	for entry in labels._entries:
		var node: Label3D = entry["node"]
		if node.billboard != BaseMaterial3D.BILLBOARD_ENABLED or not node.fixed_size or not node.no_depth_test:
			flags = false
	_check(flags, "every label is a fixed size billboard that ignores depth")
	# a pad label is written once and then left alone
	labels.set_pad_label(9999, Vector3(0.0, 1.0, 0.0), "42")
	labels._process(1.0 / 60.0)
	_check(labels.writes_total >= 1, "a new pad label writes once")
	var before := labels.writes_total
	labels._process(1.0 / 60.0)
	labels._process(1.0 / 60.0)
	_check(labels.writes_total == before, "an unchanged label writes nothing (%d then %d)" % [before, labels.writes_total])
	# the budget: 40 new labels in one frame cannot all write in that frame
	labels._process(1.0 / 60.0)
	for i in range(40):
		labels.show_float(Vector3(0.0, 1.0, 0.0), str(i), Color.WHITE)
	labels._process(1.0 / 60.0)
	_check(labels.writes_this_frame <= LabelLayer.MAX_WRITES_PER_FRAME, "40 labels in one frame stay inside the write budget (%d)" % labels.writes_this_frame)
	# the damage number is a key and a number, not a literal
	var text := LabelLayer.damage_text(3.0)
	_check(text.contains("3"), "a damage number formats its number (\"%s\")" % text)
	_check(LabelLayer.num(3.0) == "3" and LabelLayer.num(2.5) == "2.5", "the number format drops a whole number's decimal tail")


func _check_tower_levels() -> void:
	# build the first free plot the way the game does, then level it up
	var pad: SimState.PadState = null
	for candidate in st.pads:
		if candidate.active and not candidate.done and candidate.kind == &"build":
			pad = candidate
			break
	_check(pad != null, "the run has a build plot to raise")
	if pad == null:
		return
	st.player.coins = pad.cost
	pad.paid = pad.cost
	PlayerSim.complete_pad(st, pad)
	world._process(1.0 / 60.0)
	_check(st.buildings.size() == 1, "finishing the plot raises one tower")
	if st.buildings.is_empty():
		return
	var b: SimState.BuildingState = st.buildings[0]
	var entry: Dictionary = world._buildings.get(b.id, {})
	_check(not entry.is_empty(), "the tower has a node")
	var node: MeshInstance3D = entry["node"]
	_check(node.position.distance_to(Vector3(b.x, 0.0, b.y)) < 0.001, "the tower stands on its plot")
	var level_one: String = Merge.mesh_signature(node.mesh)
	b.level = 3
	world._process(1.0 / 60.0)
	var level_three: String = Merge.mesh_signature((world._buildings[b.id]["node"] as MeshInstance3D).mesh)
	_check(level_one != level_three, "a level 3 tower is a different mesh from a level 1")
	_check((world._buildings[b.id]["node"] as MeshInstance3D).mesh.get_surface_count() == 1, "a built tower is one surface")
	# and it is one draw call: one MeshInstance3D per tower, one surface each
	var towers := 0
	for child in world.board.get_children():
		if child is MeshInstance3D and child.name == "Tower":
			towers += 1
	_check(towers == st.buildings.size(), "one MeshInstance3D per built tower (%d for %d)" % [towers, st.buildings.size()])


func _check_castle() -> void:
	var one: String = Merge.mesh_signature(_merge(Stand.castle(1, false)))
	var three: String = Merge.mesh_signature(_merge(Stand.castle(3, false)))
	var damaged: String = Merge.mesh_signature(_merge(Stand.castle(3, true)))
	_check(one != three, "castle level 3 is not castle level 1")
	_check(three != damaged, "a damaged castle is not an undamaged one")
	st.castle_level = 3
	st.base_hp = st.base_max * 0.5
	world._process(1.0 / 60.0)
	_check(world._castle != null and world._castle_key == "3:true", "the world swaps the castle when its level or health changes")
	# the kennel and the hut are at the helper plots and follow the helper level
	var kennel_found := false
	for pad in st.pads:
		if pad.helper_kind == &"dog":
			kennel_found = true
	_check(world._kennel != null and kennel_found, "the kennel stands at its plot")
	if world._kennel != null:
		var want := Vector3(_helper_pad_x(&"dog") + st.bal.dog_home_offset_x, 0.0, _helper_pad_y(&"dog"))
		_check(world._kennel.position.distance_to(want) < 0.001, "the kennel is at the dog's home offset")


func _check_coins() -> void:
	var c := SimState.DropState.new()
	c.id = SimState.take_id(st)
	c.x = st.bal.base_x + 1.0
	c.y = st.bal.base_y
	c.z = 0.0
	c.worth = 5.0
	st.drops.append(c)
	world._process(1.0 / 60.0)
	_check(world.coins.drawn >= 1, "a coin on the ground is drawn")
	_check(world.coins.drawn <= st.bal.perf.coin_visible_cap, "the coin field respects its visible cap")
	_check(world.coins._mm.visible_instance_count == world.coins.drawn, "the MultiMesh draws exactly what was written")
	_check_coin_fly()


func _check_coin_fly() -> void:
	# a coin_fly event draws a coin in flight, and the flight ends inside its beat
	var before: int = world.coins.flying_count()
	st.events.append({"type": &"coin_fly", "from_x": st.bal.base_x + 3.0, "from_y": st.bal.base_y + 3.0, "to_player": true})
	world._physics_process(1.0 / 60.0)
	_check(world.coins.flying_count() == before + 1, "a coin_fly event puts one coin in flight")
	var grounded: int = world.coins.drawn
	world._process(1.0 / 60.0)
	_check(world.coins.drawn > grounded or world.coins.flying_count() > 0, "the flying coin is drawn in the one MultiMesh")
	for i in range(60):
		world._process(1.0 / 60.0)
	_check(world.coins.flying_count() == 0, "the flight ends and the drawing is gone")
	# the cap drops drawings, never the hand-off: a storm of events stays bounded
	for i in range(Coins.MAX_FLYERS + 10):
		world.coins.fly(Vector3.ZERO, Vector3.ONE)
	_check(world.coins.flying_count() == Coins.MAX_FLYERS, "the flight pool is capped at %d" % Coins.MAX_FLYERS)
	for i in range(60):
		world._process(1.0 / 60.0)


# =====================================================================================

func _spawn(count: int, around_player: bool) -> void:
	for i in range(count):
		var e: SimState.EnemyState = Waves.spawn_enemy(st)
		if around_player:
			var a: float = PI * 2.0 * float(i) / float(count)
			var r: float = 2.5 + 1.5 * float(i % 3)
			e.x = st.player.x + cos(a) * r
			e.y = st.player.y + sin(a) * r
	st.events.clear()


func _release_all() -> void:
	for e in st.enemies:
		st.release_enemy(e)
	st.enemies.clear()


func _enemy_by_id(id: int) -> SimState.EnemyState:
	for e in st.enemies:
		if e.id == id:
			return e
	return null


func _helper_pad_x(kind: StringName) -> float:
	for pad in st.pads:
		if pad.helper_kind == kind:
			return pad.x
	return 0.0


func _helper_pad_y(kind: StringName) -> float:
	for pad in st.pads:
		if pad.helper_kind == kind:
			return pad.y
	return 0.0


## The debug overlay sits on the shipped scene, so its six lines come from the table: every
## row resolves, every number is filled in, and no `{placeholder}` or key reaches the screen
## (agents.md 5).
func _check_readout() -> void:
	var text: String = world.debug._readout(world.rig.camera)
	_check(text.split("\n").size() == 6, "the readout is six lines")
	_check(not text.contains("{"), "the readout leaves no {placeholder} unfilled")
	_check(not text.contains("debug.readout."), "the readout shows its rows, not its keys")


## A player never sees the readout. The guard is that `DebugDraw` builds its label in `_ready`
## and only when it starts enabled, so a node that starts off draws nothing even when the world's
## `show_debug` turns it on afterwards: a release export starts it off (`OS.is_debug_build()`)
## and nothing can bring the label back. A test run is a debug build and cannot read the release
## path any other way, so the two states are built here by hand.
func _check_readout_gate() -> void:
	var off := DebugDraw.new()
	off.enabled = false
	get_root().add_child(off)
	off.enabled = true
	off._process(0.2)
	_check(off.get_child_count() == 0, "a readout that started off built %d nodes when it was turned on" % off.get_child_count())
	off.queue_free()
	# the positive control: the same node starting on does build the readout, so the check above
	# is about the gate and not about a node that never builds anything
	var on := DebugDraw.new()
	on.enabled = true
	get_root().add_child(on)
	var made := false
	for child in on.get_children():
		if child.name == "Readout":
			made = true
	_check(made, "a readout that started on built nothing, so the check above proves nothing")
	on.queue_free()


func _merge(node: Node3D) -> ArrayMesh:
	var mesh := Merge.bake_uncached(node)
	node.free()
	return mesh


func _check(condition: bool, what: String) -> void:
	checks += 1
	if condition:
		print("  ok   %s" % what)
	else:
		failures += 1
		printerr("  FAIL %s" % what)


func _finish() -> void:
	print("test_world: %d checks, %d failures" % [checks, failures])
	print("test_world: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


## The death beat: a corpse is born white and swollen, is shoved along the push it was given,
## and ends hidden with the flash cleared so a recycled view never comes back lit.
func _check_death_beat(pool: EnemyPool, st: SimState) -> void:
	var before := pool.death_count()
	pool.spawn_death(&"warrior", 10.0, 10.0, false, 1.0, Vector2(1.0, 0.0))
	var view: Dictionary = pool._deaths[pool._deaths.size() - 1]
	_check(int(view["flash"]) == EnemyPool.FLASH_STEPS, "a corpse is born at full white")
	var base_x: float = (view["base"] as Vector3).x
	pool._process(st.bal.enemy_hit_flash)
	var node: Node3D = view["node"]
	_check(node.scale.x > base_x * 1.2, "the corpse swells at the end of the first flash time (%.2f of %.2f)" % [node.scale.x, base_x])
	_check(node.position.x > 10.0 + EnemyPool.DEATH_KNOCK * 0.4, "the corpse is shoved along the push (x %.2f)" % node.position.x)
	pool._process(EnemyPool.DEATH_LIFE)
	_check(pool.death_count() == 0, "every corpse is released after its life (%d before)" % before)
	_check(int(view["flash"]) == 0 and not node.visible, "a released corpse is dark and hidden")


## A damage number pops: born small, larger than full size at its peak, settled by the end of
## the pop, and two numbers born together drift apart.
func _check_float_pop() -> void:
	var layer := LabelLayer.new()
	layer._ensure()
	layer.show_float(Vector3(0.0, 1.0, 0.0), "5", Color.WHITE)
	layer.show_float(Vector3(0.0, 1.0, 0.0), "6", Color.WHITE)
	var floats: Array = []
	for entry in layer._entries:
		if entry["kind"] == &"float":
			floats.append(entry)
	_check(floats.size() == 2, "two numbers are live")
	var node: Label3D = floats[0]["node"]
	_check(node.pixel_size < LabelLayer.PIXEL_SIZE, "a number is born small")
	layer._process(LabelLayer.FLOAT_LIFE * LabelLayer.FLOAT_POP * 0.6)
	_check(node.pixel_size > LabelLayer.PIXEL_SIZE * 1.2, "a number overshoots at the peak of its pop (%.5f)" % node.pixel_size)
	layer._process(LabelLayer.FLOAT_LIFE * 0.4)
	_check(absf(node.pixel_size - LabelLayer.PIXEL_SIZE) < 1e-6, "a number settles to full size")
	var other: Label3D = floats[1]["node"]
	_check(not is_equal_approx(node.position.x, other.position.x), "two numbers born together drift apart")
	layer.free()


## The camera frames its target below the HUD bar: the ground shift is up the far diagonal and
## its size is half the bar's share of the view, in ground units.
func _check_frame_drop() -> void:
	var rig: CameraRig = world.rig
	_check(rig.frame_top > Hud.BAR_HEIGHT, "the world gives the rig the HUD bar's height (%.1f)" % rig.frame_top)
	var shift: Vector3 = rig._frame_shift()
	var view_h: float = rig.get_viewport().get_visible_rect().size.y
	var want: float = 0.5 * rig.frame_top / view_h * rig.camera.size / (CameraRig.OFFSET.y / CameraRig.OFFSET.length())
	_check(absf(shift.length() - want) < 1e-4, "the shift is %.4f ground units, wanted %.4f" % [shift.length(), want])
	_check(shift.x < 0.0 and shift.z < 0.0 and is_equal_approx(shift.x, shift.z), "the shift runs up the far diagonal")
	_check(is_equal_approx(rig.zoom, world.state.bal.run_camera_zoom), "the run's camera is at Balance.run_camera_zoom (%.2f)" % rig.zoom)
	var saved: float = rig.frame_top
	rig.frame_top = 0.0
	_check(rig._frame_shift() == Vector3.ZERO, "with no bar the rig frames on the middle")
	rig.frame_top = saved
