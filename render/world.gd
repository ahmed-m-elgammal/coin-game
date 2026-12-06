class_name WorldView
extends Node3D
## The world: it reads `SimState` and writes nodes, and it never writes state
## (docs/ARCHITECTURE.md section 11, agents.md section 3).
##
## What it owns: the board (ground, castle, pads, tables, huts, kennels), the tower map keyed
## by building id, the helper and shot maps, the scenery sectors, the enemy pool, the coin
## field and the label layer. What it does not own: any number a player feels. Every position,
## radius, cost and level comes from the simulation or from the data the simulation was built
## from; the only constants in this file are about drawing.
##
## The one thing here that is not a pure read is the step: the world calls `Sim.step` (through
## the `Game` autoload when it is running) because a scene has to have one clock. `autopilot`
## exists so the screenshot and perf tools can play a run to wave 20 with no input; the
## shipped path never sets it.

## Start a run on boot when nothing else has. The title screen owns starting a run from E6 on
## (`ui/title_screen.gd` sends the intent to `Game`, `run_started` lands here), so the shipped
## scene sets this false; a tool that wants a run with no screen in the way sets it true.
@export var autostart := false
## Play the run with the bench's own autopilot instead of the touch stick. Tools only.
@export var autopilot := false
## The debug readout in the corner: draw calls, the enemy pool, the label budget. A debug
## build has it on and a release export starts with it off, the same rule `render/debug_draw.gd`
## states for itself; a perf session can force it on in the scene. Even forced on, a release
## export draws nothing, because the readout builds its label in `_ready` and only when it
## starts enabled, and a release export starts it off. `tests/test_world.gd` checks that.
@export var show_debug := OS.is_debug_build()
## The title screen's backdrop run plays whenever no real run is on the board. The shipped
## scene turns it on; tests and tools that attach their own states leave it off.
@export var showcase_on_boot := false
## True while the title screen's backdrop run is on the board.
var showcase := false
var _courtyard: Courtyard = null

## Drawing choices for the backdrop: which seed it replays, how many steps it is played ahead
## so the board already has towers on it, how tight the camera sits and how fast it orbits.
const SHOWCASE_SEED := 2026
const SHOWCASE_MAX_WARMUP_STEPS := 40000
const SHOWCASE_WAVE := 5
const SHOWCASE_TOWERS := 4
const SHOWCASE_ENEMIES := 5
## The castle sits this far below the screen's middle, in half-heights, so it centres in the
## room between the logo and the Play button instead of in the whole screen.
const SHOWCASE_LOWER := 0.17
const SHOWCASE_ZOOM := 0.95
const SHOWCASE_ORBIT_RATE := 0.12

## How high a plot's price floats above it. The prototype anchors its label 0.3 tiles up and
## pushes the block down 18 px, which lands the price just over the top corner of the marker.
const PAD_LABEL_Y := 0.34

@onready var rig: CameraRig = $CameraRig
@onready var scenery: Scenery = $Scenery
@onready var enemies: EnemyPool = $Enemies
@onready var labels: LabelLayer = $Labels
@onready var coins: Coins = $Coins
@onready var debug: DebugDraw = $Debug
@onready var units: Node3D = $Units
@onready var board: Node3D = $Board

## The run being drawn. Set by `attach`, or read from the `Game` autoload at boot.
var state: SimState = null

## building id -> {"node": MeshInstance3D, "table": MeshInstance3D, "level": int, "type": StringName}
var _buildings: Dictionary = {}
## pad id -> {"node": Node3D, "fill": MeshInstance3D, "paid": float}
var _pads: Dictionary = {}
## helper id -> {"node": Node3D, "kind": StringName, "level": int}
var _helpers: Dictionary = {}
## shot id -> {"node": MeshInstance3D, "type": StringName}
var _shots: Dictionary = {}
var _player: Node3D = null
var _castle: Node3D = null
var _castle_key := ""
var _hut: Node3D = null
var _hut_level := -1
var _kennel: Node3D = null
var _kennel_level := -1
var _ground: Node3D = null
var _clutter: Clutter = null
var _accum := 0.0
var _dir := Vector2.ZERO
var _steer := PackedFloat64Array([0.0, 0.0])
var _t := 0.0
var _game = null


func _ready() -> void:
	# the one scaling policy: the design size follows the window's orientation
	if get_node_or_null("ViewportPolicy") == null:
		var policy := ViewportPolicy.new()
		policy.name = "ViewportPolicy"
		add_child(policy)
	set_process(true)
	set_physics_process(true)
	_resolve()
	if rig != null:
		# The board is framed on the middle of the view, as the prototype frames it. The rig used
		# to slide its target down by the HUD bar, which at a phone's aspect put a band of empty
		# ground above the castle; the bar sits over the top of the view instead, and the safe
		# area keeps the HUD itself clear of a notch.
		rig.frame_top = 0.0
	_game = get_node_or_null("/root/Game")
	var touch: Node = stick()
	if touch != null:
		touch.connect("moved", _on_stick_moved)
		touch.connect("released", _on_stick_released)
	if debug != null:
		debug.enabled = show_debug
		debug.scenery = scenery
		debug.pool = enemies
		debug.labels = labels
		debug.coins = coins
		debug.rig = rig
	var existing: SimState = null
	if _game != null:
		_game.run_started.connect(_on_run_started)
		_game.run_abandoned.connect(_on_run_abandoned)
	if _game != null and _game.state != null:
		existing = _game.state
	elif autostart:
		existing = _start_run()
	if existing != null:
		attach(existing)
	elif showcase_on_boot and _game != null and _game.state == null:
		start_showcase()


## A run started anywhere in the app (the title screen, or the run end screen's play again)
## is drawn here. The world listens to the autoload rather than being handed a state by a
## screen, which is what keeps `ui/` out of `render/` (agents.md 3).
## Put the courtyard round the showcase board, and take it away for a real run.
func _dress_courtyard(run: SimState) -> void:
	if _courtyard == null:
		_courtyard = Courtyard.new()
		_courtyard.name = "Courtyard"
		add_child(_courtyard)
	_courtyard.build(Vector3(run.bal.base_x, 0.0, run.bal.base_y), SHOWCASE_SEED)


func _on_run_started(run: SimState) -> void:
	attach(run)


## The run was dropped (the title screen): clear the board so nothing of it is left behind.
func _on_run_abandoned() -> void:
	attach(null)
	if showcase_on_boot:
		start_showcase()


## The title screen's backdrop: a run the autopilot has already played a few waves of, drawn
## live with the camera orbiting it, so the game looks alive before a thumb touches it (the
## prototype's own title does the same, main.ts showcase). It is a real simulation on its own
## `SimState`, never the autoload's, so no screen, save or sound ever sees it. When it ends it
## starts over.
func start_showcase() -> void:
	var reg: DataRegistry = Sim.catalog()
	if reg == null or not reg.is_frozen():
		return
	var run_id: StringName = &""
	for id in reg.runs.keys():
		run_id = id
		break
	var run := Sim.create(SHOWCASE_SEED, 0, Cards.starter_deck(reg.cards), null, &"normal", run_id, reg)
	if run == null:
		return
	var dt: float = Sim.step_dt(run)
	var steer := PackedFloat64Array([0.0, 0.0])
	# play ahead until the board has towers up and enemies walking in, so the first frame
	# of the title already looks like a game in progress
	for i in SHOWCASE_MAX_WARMUP_STEPS:
		SimAutopilot.steer(run, steer)
		Sim.step(run, dt, steer[0], steer[1])
		SimAutopilot.economy(run)
		SimAutopilot.resolve_offer(run)
		if run.over:
			break
		if run.wave >= SHOWCASE_WAVE and run.buildings.size() >= SHOWCASE_TOWERS and run.enemies.size() >= SHOWCASE_ENEMIES and not run.offer_active:
			break
	attach(run)
	showcase = true
	_dress_courtyard(run)
	labels.visible = false
	rig.follow = false
	rig.zoom = SHOWCASE_ZOOM
	rig.camera.size = CameraRig.size_for_viewport(get_viewport().get_visible_rect().size) / rig.zoom
	var vp := get_viewport().get_visible_rect().size
	# upright, the castle goes up into the room above the stacked menus instead of down
	rig.camera.v_offset = (SHOWCASE_LOWER if vp.x >= vp.y else -SHOWCASE_LOWER * 0.5) * rig.camera.size
	rig.global_position = Vector3(run.bal.base_x, 0.0, run.bal.base_y)


## Draw a run. Safe to call twice: the previous board is freed first.
func attach(run: SimState) -> void:
	_resolve()
	# a run drawn from outside is a real one: the backdrop's camera and labels go back
	if showcase:
		showcase = false
		labels.visible = true
		if _courtyard != null:
			_courtyard.free()
			_courtyard = null
		rig.follow = true
		rig.rotation = Vector3.ZERO
		# the showcase lowers the camera under the logo; a real run frames itself below the HUD
		# bar instead, and its zoom is data (Balance.run_camera_zoom), set just below
		rig.camera.v_offset = 0.0
	state = run
	_clear_board()
	_accum = 0.0
	_dir = Vector2.ZERO
	if state == null:
		return
	var bal: Balance = state.bal
	var perf: Perf = bal.perf if bal != null else null
	# the run's camera distance is data (Balance.run_camera_zoom); the title's showcase sets its
	# own right after it attaches
	rig.zoom = bal.run_camera_zoom
	rig.shake_decay = bal.shake_decay
	rig.shake_reach = bal.shake_reach
	if rig.is_inside_tree() and rig.camera != null:
		rig._apply_viewport()
	if _ground != null:
		_ground.free()
	_ground = StandIns.ground(bal.world_size, bal.world_play_radius, bal.world_clearing_radius, state.seed_value)
	_ground.position = Vector3(bal.base_x, 0.0, bal.base_y)
	board.add_child(_ground)
	# the ground's dressing: tufts, flowers and mushrooms, drawn from the run's own seed so
	# the same seed gives the same field. Render only, nothing solid, nothing in the run.
	if _clutter != null:
		_clutter.free()
	_clutter = Clutter.new()
	_clutter.name = "Clutter"
	board.add_child(_clutter)
	_clutter.build(bal, state.seed_value)
	scenery.build(state.props, bal, perf)
	enemies.setup(perf, state.enemy_defs, state.bal.enemy_hit_flash, state.bal.hit_tint_strength,
			state.bal.enemy_lunge_cast, state.bal.enemy_heal_flash)
	coins.setup(perf)
	_build_castle()
	_build_homes()
	_sync_pads()
	_sync_buildings()
	_sync_helpers()
	_sync_shots()
	_sync_player(true)
	rig.target = _player


## The number of draw calls the engine issued last frame. T5.6 reads this.
func draw_calls() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func render_objects() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))


# =====================================================================================
# The clock
# =====================================================================================

func _physics_process(delta: float) -> void:
	if state == null:
		return
	_resolve()
	var dt: float = Sim.step_dt(state)
	_accum += delta
	var steps := 0
	while _accum >= dt and steps < 4:
		_accum -= dt
		steps += 1
		_step(dt)
		_drain_events()


func _step(dt: float) -> void:
	if autopilot or showcase:
		SimAutopilot.steer(state, _steer)
		Sim.step(state, dt, _steer[0], _steer[1])
		# the same two calls the bench makes, so a played run and a bench run are one run
		SimAutopilot.economy(state)
		SimAutopilot.resolve_offer(state)
		return
	var dir_x := 0.0
	var dir_y := 0.0
	if _dir != Vector2.ZERO:
		var world_dir := CameraRig.screen_to_world_dir(rig.camera, _dir)
		dir_x = world_dir.x
		dir_y = world_dir.z
	# step through the autoload only when it owns this run; a test that built its own state
	# steps that state directly
	if _game != null and _game.state == state:
		_game.step(dt, dir_x, dir_y)
	else:
		Sim.step(state, dt, dir_x, dir_y)


## The simulation publishes data, never text (agents.md section 5). The world turns the two
## event kinds it can draw into drawing, and leaves the rest to the HUD E6 owns.
func _drain_events() -> void:
	if state.events.is_empty():
		return
	# the audio layer reads the same frame of events, then the renderer draws from it
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("handle") and not showcase:
		sfx.handle(state, state.events)
	for event in state.events:
		match event["type"]:
			&"enemy_died":
				var def: EnemyDef = state.enemy_defs.get(event["kind"])
				var scale := 1.0
				if def != null and def.radius > 0.0:
					scale = (state.bal.boss_radius / def.radius) if event["boss"] else 1.0
				# the shove runs away from the castle, the way the defence is facing
				var away := Vector2(event["x"] - state.bal.base_x, event["y"] - state.bal.base_y)
				if event["boss"]:
					rig.add_trauma(state.bal.shake_boss_death)
				enemies.spawn_death(event["kind"], event["x"], event["y"], event["boss"], scale, away.normalized())
			&"text":
				if event["key"] == &"float.damage":
					labels.show_float(
						Vector3(event["x"], 1.25, event["y"]),
						LabelLayer.damage_text(float(event["params"].get("n", 0.0))),
						Color(1.0, 0.45, 0.40),
					)
			&"base_hit":
				rig.add_trauma(state.bal.shake_castle_hit)
			&"coin_fly":
				var from := Vector3(float(event["from_x"]), 0.5, float(event["from_y"]))
				coins.fly(from, _coin_target(event, from))
	state.events.clear()


## Where a flying coin lands: the player for a collection, the table for a kill's loot, the
## plot for a payment. The event carries the destination's id, never a position, so the coin
## lands where the thing is drawn even when the simulation moved it between the event and the
## frame.
func _coin_target(event: Dictionary, fallback: Vector3) -> Vector3:
	if bool(event.get("to_player", false)) and state.player != null:
		return Vector3(state.player.x, 0.5, state.player.y)
	if event.has("to_tower"):
		for b in state.buildings:
			if b.id == event["to_tower"]:
				return Vector3(b.tx, 0.6, b.ty)
	if event.has("to_pad"):
		for pad in state.pads:
			if pad.id == event["to_pad"]:
				return Vector3(pad.x, 0.4, pad.y)
	if event.has("to_helper"):
		for h in state.helpers:
			if h.id == event["to_helper"]:
				return Vector3(h.x, 0.5, h.y)
	return fallback


# =====================================================================================
# The frame
# =====================================================================================

func _process(delta: float) -> void:
	if state == null:
		return
	_resolve()
	_t += delta
	if showcase:
		rig.rotation.y += delta * SHOWCASE_ORBIT_RATE
		if state.over:
			start_showcase()
			return
	var camera: Camera3D = rig.camera
	_sync_player(false)
	enemies.sync(state.enemies, camera, _t, delta)
	_sync_buildings()
	_sync_pads(delta)
	_sync_helpers()
	_sync_shots()
	_sync_castle()
	_sync_homes()
	coins.sync(state.drops, state.buildings, state.player, _t)
	_sync_pad_labels(camera)


func _sync_player(force: bool) -> void:
	var p: SimState.PlayerState = state.player
	if p == null:
		return
	if _player == null:
		_player = StandIns.hero(state.hero.scene_path if state.hero != null else "")
		_player.name = "Player"
		StandIns.arm_hero(_player, state.hero)
		units.add_child(_player)
		if rig != null:
			rig.target = _player
	_player.position = Vector3(p.x, 0.0, p.y)
	var facing := Vector3(p.x + p.face_x, 0.0, p.y + p.face_y)
	var view := _player as UnitView
	if view != null:
		if view.is_inside_tree():
			view.face_towards_smooth(facing, 1.0 if force else get_process_delta_time())
		else:
			view.rotation.y = atan2(p.face_x, p.face_y)
		view.set_moving(p.moving)
	else:
		_player.rotation.y = atan2(p.face_x, p.face_y)


func _sync_buildings() -> void:
	for b in state.buildings:
		var entry: Dictionary = _buildings.get(b.id, {})
		if entry.is_empty():
			var def: TowerDef = state.tower_defs.get(b.type)
			var node := StandIns.tower(b.type, def, b.level)
			node.position = Vector3(b.x, 0.0, b.y)
			board.add_child(node)
			var table := MeshInstance3D.new()
			table.name = "Table"
			table.mesh = StandIns.table_mesh()
			table.position = Vector3(b.tx, 0.0, b.ty)
			board.add_child(table)
			entry = {"node": node, "table": table, "level": b.level, "type": b.type}
			_buildings[b.id] = entry
		elif entry["level"] != b.level:
			# a level is a different silhouette, so it is a different baked mesh, not a scale
			var def: TowerDef = state.tower_defs.get(b.type)
			(entry["node"] as MeshInstance3D).mesh = StandIns.tower_mesh(b.type, def, b.level)
			entry["level"] = b.level
		var tower: MeshInstance3D = entry["node"]
		# the tower turns its head to what it is shooting at; aim_x, aim_y is a unit vector
		if b.aim_x != 0.0 or b.aim_y != 0.0:
			tower.rotation.y = atan2(b.aim_x, b.aim_y)
		# a hexed tower goes flat violet until the hex wears off, so a tower that has stopped
		# firing says why instead of reading as broken. One shared material, no extra draw call
		var hexed: bool = b.disabled_t > 0.0
		if bool(entry.get("hexed", false)) != hexed:
			tower.material_override = StandIns.tower_hex_material() if hexed else null
			entry["hexed"] = hexed
	var live: Dictionary = {}
	for b in state.buildings:
		live[b.id] = true
	for id in _buildings.keys():
		if not live.has(id):
			var entry: Dictionary = _buildings[id]
			(entry["node"] as Node).queue_free()
			(entry["table"] as Node).queue_free()
			_buildings.erase(id)


func _sync_pads(delta: float = 0.0) -> void:
	var coins: float = state.player.coins if state.player != null else 0.0
	# the affordable pulse is one sine for the whole board, which is what the prototype's
	# own single clock does: every plot the player can pay breathes together
	var pulse := (sin(_t * 6.0) + 1.0) * 0.5
	StandIns.set_pad_frame_pulse(0.75 + pulse * 0.25)
	for pad in state.pads:
		var entry: Dictionary = _pads.get(pad.id, {})
		if entry.is_empty():
			var node := StandIns.pad()
			node.position = Vector3(pad.x, 0.0, pad.y)
			board.add_child(node)
			entry = {
				"node": node,
				"fill": node.get_node_or_null("Fill"),
				"frame": node.get_node_or_null("Frame"),
				"pop": 1.0,
			}
			_pads[pad.id] = entry
		var node: Node3D = entry["node"]
		node.visible = pad.active
		# a plot pops in over half a second, and an upgrade plot is drawn at 0.72 of a build
		# plot: both are the prototype's own numbers (view.ts, syncPads)
		entry["pop"] = maxf(0.0, float(entry["pop"]) - delta * 2.0)
		var pop: float = entry["pop"]
		var grow: float = 1.0 + sin(pop * PI * 3.0) * pop * 0.25
		if pad.small:
			grow *= StandIns.PAD_SMALL_SCALE
		node.scale = Vector3(grow, 1.0, grow)
		var left: float = maxf(0.0, pad.cost - pad.paid)
		var affordable: bool = pad.active and not pad.done and coins > 0.0 and coins >= left
		var frame: MeshInstance3D = entry["frame"]
		if frame != null:
			frame.material_override = StandIns.pad_frame_material(affordable)
			# the rim is planted: a plot the player can pay brightens and breathes, it does not
			# lift off the ground, because a rim that floats reads as a sticker instead of a
			# socket. The height it sits at is the pad's own, in StandIns.pad.
		var fill: MeshInstance3D = entry["fill"]
		if fill != null:
			var frac: float = 0.0
			if pad.cost > 0.0:
				frac = clampf(pad.paid / pad.cost, 0.0, 1.0)
			fill.visible = pad.active and not pad.done and frac > 0.0
			if fill.visible:
				# the fill grows from the near edge like a bar, not out from the middle
				fill.scale = Vector3(1.0, 1.0, maxf(frac, 0.001))
	var live: Dictionary = {}
	for pad in state.pads:
		live[pad.id] = true
	for id in _pads.keys():
		if not live.has(id):
			((_pads[id]["node"]) as Node).queue_free()
			_pads.erase(id)


## Pad prices, at the plots the player can act on and inside the label distance the budget
## sets. A plot that is built or locked keeps no label, which is most of them.
func _sync_pad_labels(camera: Camera3D) -> void:
	if labels == null:
		return
	var bal: Balance = state.bal
	var max_d: float = bal.perf.label_max_distance if bal.perf != null else 18.0
	var focus := Vector3(state.player.x, 0.0, state.player.y)
	var coins: float = state.player.coins if state.player != null else 0.0
	var live: Array = []
	for pad in state.pads:
		if not pad.active or pad.done:
			continue
		var pos := Vector3(pad.x, PAD_LABEL_Y, pad.y)
		if focus.distance_to(pos) > max_d:
			continue
		# a label for a plot off screen is a text reshape nobody sees
		if camera != null and not camera.is_position_in_frustum(Vector3(pad.x, 0.0, pad.y)):
			continue
		var left: float = maxf(0.0, pad.cost - pad.paid)
		# a price the player can pay turns green, the prototype's own cue
		var colour: Color = LabelLayer.PAD_COLOUR_AFFORDABLE if coins > 0.0 and coins >= left else LabelLayer.PAD_COLOUR
		labels.set_pad_label(pad.id, pos, LabelLayer.num(left), colour)
		live.append(pad.id)
	labels.retain_pads(live)


func _sync_helpers() -> void:
	for h in state.helpers:
		var entry: Dictionary = _helpers.get(h.id, {})
		if entry.is_empty() or entry["kind"] != h.kind:
			if not entry.is_empty():
				((entry["node"]) as Node).queue_free()
			var node := StandIns.helper(h.kind)
			node.position = Vector3(h.x, 0.0, h.y)
			board.add_child(node)
			entry = {"node": node, "kind": h.kind}
			_helpers[h.id] = entry
		var node: Node3D = entry["node"]
		node.position = Vector3(h.x, 0.0, h.y)
		node.rotation.y = atan2(h.face_x, h.face_y)
	var live: Dictionary = {}
	for h in state.helpers:
		live[h.id] = true
	for id in _helpers.keys():
		if not live.has(id):
			((_helpers[id]["node"]) as Node).queue_free()
			_helpers.erase(id)


func _sync_shots() -> void:
	for s in state.shots:
		var entry: Dictionary = _shots.get(s.id, {})
		if entry.is_empty() or entry["type"] != s.type:
			if not entry.is_empty():
				((entry["node"]) as Node).queue_free()
			var node := MeshInstance3D.new()
			node.name = "Shot"
			node.mesh = StandIns.shot_mesh(s.type)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			board.add_child(node)
			entry = {"node": node, "type": s.type}
			_shots[s.id] = entry
		var node: MeshInstance3D = entry["node"]
		node.position = Vector3(s.x, s.z, s.y)
		var dx: float = s.tx - s.x
		var dy: float = s.ty - s.y
		if dx * dx + dy * dy > 1e-6:
			node.rotation.y = atan2(dx, dy)
	var live: Dictionary = {}
	for s in state.shots:
		live[s.id] = true
	for id in _shots.keys():
		if not live.has(id):
			((_shots[id]["node"]) as Node).queue_free()
			_shots.erase(id)


func _build_castle() -> void:
	_castle_key = ""
	_sync_castle()


func _sync_castle() -> void:
	var bal: Balance = state.bal
	var damaged: bool = state.base_hp < state.base_max
	var key := "%d:%s" % [state.castle_level, damaged]
	if key == _castle_key:
		return
	_castle_key = key
	if _castle != null:
		_castle.free()
	_castle = StandIns.castle(state.castle_level, damaged)
	_castle.position = Vector3(bal.base_x, 0.0, bal.base_y)
	board.add_child(_castle)


## The kennel and the hut stand at their plot's home offset, and their level is the helper's
## level, so the board shows how far a helper has come.
func _build_homes() -> void:
	_hut_level = -1
	_kennel_level = -1
	_sync_homes()


func _sync_homes() -> void:
	var bal: Balance = state.bal
	for pad in state.pads:
		if pad.helper_kind == &"dog":
			var level: int = int(state.helper_levels.get("dog", 0))
			if level != _kennel_level:
				_kennel_level = level
				if _kennel != null:
					_kennel.free()
				_kennel = StandIns.kennel(maxi(level, 1))
				_kennel.position = Vector3(pad.x + bal.dog_home_offset_x, 0.0, pad.y)
				board.add_child(_kennel)
		elif pad.helper_kind == &"peon":
			var level: int = int(state.helper_levels.get("peon", 0))
			if level != _hut_level:
				_hut_level = level
				if _hut != null:
					_hut.free()
				_hut = StandIns.hut(maxi(level, 1))
				_hut.position = Vector3(pad.x + bal.peon_home_offset_x, 0.0, pad.y)
				board.add_child(_hut)


func _clear_board() -> void:
	for map in [_buildings, _pads, _helpers, _shots]:
		for key in map.keys():
			var entry: Dictionary = map[key]
			for child in entry.values():
				if child is Node:
					(child as Node).queue_free()
		map.clear()
	for node in [_castle, _hut, _kennel, _player]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_castle = null
	_hut = null
	_kennel = null
	_player = null
	_castle_key = ""
	_hut_level = -1
	_kennel_level = -1


# =====================================================================================
# Boot
# =====================================================================================

## A run with no one to start it: the seed is the clock's, which is the one place a run may
## pick its own seed (ARCHITECTURE 7.2 allows it at creation, never inside a step).
func _start_run() -> SimState:
	if _game != null and _game.has_method("start_run"):
		if _game.start_run():
			return _game.state
		return null
	# no autoload (a --script run): build the same run the game would
	var reg: DataRegistry = Sim.catalog()
	if reg == null or not reg.is_frozen():
		return null
	var seed_value := int(Time.get_unix_time_from_system()) ^ int(Time.get_ticks_usec())
	return Sim.create(seed_value)


## Resolve the child nodes. `@onready` covers the shipped scene, but a test or a tool can
## call `attach` before the scene has entered the tree, and a renderer that only works after
## one frame of boot is a renderer that fails in the first test that touches it.
func _resolve() -> void:
	if rig == null:
		rig = get_node_or_null("CameraRig") as CameraRig
	if scenery == null:
		scenery = get_node_or_null("Scenery") as Scenery
	if enemies == null:
		enemies = get_node_or_null("Enemies") as EnemyPool
	if labels == null:
		labels = get_node_or_null("Labels") as LabelLayer
	if coins == null:
		coins = get_node_or_null("Coins") as Coins
	if debug == null:
		debug = get_node_or_null("Debug") as DebugDraw
	if units == null:
		units = get_node_or_null("Units") as Node3D
	if board == null:
		board = get_node_or_null("Board") as Node3D


## The touch stick lives inside the HUD's safe-area screen layer; find it by name so a layout
## change of the HUD cannot silently leave the hero unsteerable again.
func stick() -> Node:
	return find_child("TouchStick", true, false)


func _on_stick_moved(dir: Vector2) -> void:
	_dir = dir


func _on_stick_released() -> void:
	_dir = Vector2.ZERO
