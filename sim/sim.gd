class_name Sim
extends RefCounted
## The simulation entry point: build a run from a seed, step it, log a wave, hash a replay.
##
## A run is a pure function of (run_id, threat_tier, deck, seed, input timeline) — agents.md
## section 4. Nothing here touches a Node, a clock or the global generator, so the bench can
## play ten thousand runs headless and a bug report is a seed plus a wave number.

const BALANCE_PATH := "res://data/balance.tres"
const TAU := 6.283185307179586

## The input timeline replay_hash plays. Input, not tuning: it is the same for every seed so
## two runs of one seed must produce the same event hash.
const REPLAY_DIRS := [
	[0.0, 0.0], [1.0, 0.0], [0.6, 0.8], [0.0, 1.0], [-0.8, 0.6],
	[0.0, 0.0], [-1.0, 0.0], [-0.5, -0.87], [0.0, -1.0], [0.87, -0.5],
	[0.0, 0.0], [1.0, 0.0], [0.0, -1.0], [-1.0, 0.0], [0.0, 1.0],
	[0.7, 0.7], [-0.7, 0.7], [0.0, 0.0], [0.3, -0.95], [0.0, 0.0],
]
const REPLAY_FRAMES_PER_SEGMENT := 30

static var _balance_cache: Balance = null


## The balance resource, loaded once. E3 replaces this with the frozen registry (Data.balance);
## until then the simulation reads data/balance.tres directly, which is why this is the only
## place in sim/ that loads a file.
static func balance() -> Balance:
	if _balance_cache == null:
		_balance_cache = load(BALANCE_PATH) as Balance
	return _balance_cache


## The fixed step this balance runs at (ARCHITECTURE 7.2: the step is the only clock).
static func step_dt(st: SimState) -> float:
	return 1.0 / float(st.bal.sim_hz)


## A fresh run at wave 0, with its props placed and its pads unlocked for nothing.
static func create(seed_value: int, threat_tier: int = 0, deck: Array = [], bal: Balance = null, difficulty: StringName = &"normal", run_id: StringName = &"tier_00") -> SimState:
	var st := SimState.new()
	st.bal = bal if bal != null else balance()
	st.rng = SimRng.new(seed_value)
	st.mods = CardMods.new()
	st.stats = SimStats.new()
	st.stats.last = st.stats.snapshot()
	st.run_id = run_id
	st.threat_tier = threat_tier
	st.seed_value = seed_value
	st.difficulty = difficulty
	st.deck = deck.duplicate()
	st.card_counts = {}
	st.helper_levels = {"dog": 0, "peon": 0}

	var p := SimState.PlayerState.new()
	p.x = st.bal.player_start_x
	p.y = st.bal.player_start_y
	p.sword_dmg = st.bal.sword_dmg
	p.bow_dmg = st.bal.bow_dmg
	p.speed = st.bal.player_speed
	st.player = p
	st.base_hp = st.bal.base_hp
	st.base_max = st.bal.base_hp
	st.castle_level = 1
	st.wave = 0
	st.wave_timer = st.bal.wave_first_delay

	for row in st.bal.pads:
		var pad := SimState.PadState.new()
		pad.id = SimState.take_id(st)
		pad.kind = StringName(row["kind"])
		pad.tower_type = StringName(row.get("tower_type", ""))
		pad.helper_kind = StringName(row.get("helper_kind", ""))
		pad.x = float(row["x"])
		pad.y = float(row["y"])
		pad.cost = float(row["cost"])
		pad.unlock = int(row["unlock"])
		pad.repeat = bool(row.get("repeat", false))
		st.pads.append(pad)

	st.scratch_goal = SimState.PointState.new()
	Waves.update_unlocks(st)
	place_props(st)
	return st


## Places the clearing's scenery: trees, rocks, stumps and logs, in the prototype's order and
## with the prototype's reserved areas. Random site 1 in ARCHITECTURE 7.3.
static func place_props(st: SimState) -> void:
	var bal: Balance = st.bal
	# reserved areas: the player's start, the pads, the towers' tables, the kennel and the hut
	var keep: Array = [{"x": bal.player_start_x, "y": bal.player_start_y, "r": bal.prop_keep_player}]
	for row in bal.pads:
		var kind: StringName = StringName(row["kind"])
		keep.append({
			"x": float(row["x"]),
			"y": float(row["y"]),
			"r": bal.prop_keep_pad_tower if kind == &"build" else bal.prop_keep_pad_other,
		})
		var helper: StringName = StringName(row.get("helper_kind", ""))
		if helper == &"dog":
			keep.append({"x": float(row["x"]) + bal.dog_home_offset_x, "y": float(row["y"]), "r": bal.prop_keep_dog})
		elif helper == &"peon":
			keep.append({"x": float(row["x"]) + bal.peon_home_offset_x, "y": float(row["y"]), "r": bal.prop_keep_peon})

	for kind_row in bal.prop_kinds:
		var models: Array = kind_row["models"]
		var count: int = int(kind_row["count"])
		for n in range(count):
			# a few attempts per item; if there is no room, it is skipped
			for tries in range(bal.prop_tries):
				var a: float = st.rng.next_float() * TAU
				var r0: float = float(kind_row["r0"])
				var r1: float = float(kind_row["r1"])
				var r: float = sqrt(r0 * r0 + st.rng.next_float() * (r1 * r1 - r0 * r0))
				var prop := SimState.PropState.new()
				prop.model = StringName(models[n % models.size()])
				prop.x = bal.base_x + cos(a) * r
				prop.y = bal.base_y + sin(a) * r
				prop.rot = st.rng.next_float() * TAU
				prop.scale = st.rng.next_range(float(kind_row["s0"]), float(kind_row["s1"]))
				var parts: Array = SimCollision.prop_solids(bal, prop)
				var reach: float = bal.prop_min_reach
				for part in parts:
					reach = maxf(reach, part.r + SimCollision.hypot(part.hx, part.hy))
				var blocked: bool = false
				for k in keep:
					if SimCollision.dist(float(k["x"]), float(k["y"]), prop.x, prop.y) < float(k["r"]) + reach:
						blocked = true
						break
				if blocked:
					continue
				# leave a gap between obstacles wide enough to walk through
				for s in st.solids:
					for part in parts:
						if SimCollision.solid_gap(s, part) < bal.prop_min_gap:
							blocked = true
							break
					if blocked:
						break
				if blocked:
					continue
				st.props.append(prop)
				for part in parts:
					st.solids.append(part)
				break


## One fixed step: the seven systems in the order the balance depends on (ARCHITECTURE 7.1).
## `dir_x` / `dir_y` are the stick vector as doubles, not a Vector2: Godot's Vector2 is single
## precision and a run is thousands of steps long.
static func step(st: SimState, dt: float, dir_x: float, dir_y: float) -> void:
	if st.over:
		return
	# a card offer pauses the run until one is picked; E8 draws the hand, E2 has no cards
	if st.offer != null:
		return
	if st.cards_pending > 0:
		st.cards_pending -= 1
	st.t += dt
	Waves.update_waves(st, dt)
	PlayerSim.update_player(st, dt, dir_x, dir_y)
	Enemies.update_enemies(st, dt)
	Towers.update_buildings(st, dt)
	Projectiles.update_shots(st, dt)
	Drops.update_drops(st, dt)
	Helpers.update_helpers(st, dt)


## Plays a fixed input timeline on one seed and hashes the events it produced. The determinism
## test calls this twice per seed and fails when the two differ (ARCHITECTURE 7.2, T2.3).
static func replay_hash(seed_value: int, threat_tier: int = 0, deck: Array = []) -> int:
	var st := create(seed_value, threat_tier, deck)
	var h: int = 0
	var frames: int = REPLAY_DIRS.size() * REPLAY_FRAMES_PER_SEGMENT
	var dt: float = step_dt(st)
	for f in range(frames):
		var dir: Array = REPLAY_DIRS[f / REPLAY_FRAMES_PER_SEGMENT]
		step(st, dt, float(dir[0]), float(dir[1]))
		for event in st.events:
			h = (h * 31 + str(event).hash()) & 0x7FFFFFFF
		st.events.clear()
	h = (h * 31 + st.next_id_counter) & 0x7FFFFFFF
	return h
