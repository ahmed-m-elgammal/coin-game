class_name Sim
extends RefCounted
## The simulation entry point: build a run from a seed, step it, log a wave, hash a replay.
##
## A run is a pure function of (run_id, threat_tier, deck, seed, input timeline) — agents.md
## section 4. Nothing here touches a Node, a clock or the global generator, so the bench can
## play ten thousand runs headless and a bug report is a seed plus a wave number.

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

static var _catalog: DataRegistry = null
static var _balance_cache: Balance = null


## The frozen content registry, loaded once per process (ARCHITECTURE 6.4). The bench, the
## tests and the game all read content through this, and a test can point it at its own data
## set with set_catalog.
static func catalog() -> DataRegistry:
	if _catalog == null:
		_catalog = DataRegistry.load_all()
	return _catalog


## Use a different data set for the rest of this process. Tests only.
static func set_catalog(reg: DataRegistry) -> void:
	_catalog = reg
	_balance_cache = reg.balance if reg != null else null


## The balance resource, from the registry.
static func balance() -> Balance:
	if _balance_cache == null:
		_balance_cache = catalog().balance
	return _balance_cache


## The fixed step this balance runs at (ARCHITECTURE 7.2: the step is the only clock).
static func step_dt(st: SimState) -> float:
	return 1.0 / float(st.bal.sim_hz)


## A fresh run at wave 0, with its props placed and its pads unlocked for nothing.
##
## The run is assembled from three pieces of content (ARCHITECTURE 5.10): the `RunDef` names
## the mode and its wave structure, the `ThreatDef` the tier and its health multiplier, and
## that tier's `BossDef` the thing standing on the last wave. A field a `RunDef` leaves at
## its empty default inherits the matching `Balance` value, so a mode only states what it
## changes.
static func create(seed_value: int, threat_tier: int = 0, deck: Array = [], bal: Balance = null, difficulty: StringName = &"normal", run_id: StringName = &"threat", reg: DataRegistry = null, levels: Dictionary = {}, hero_id: StringName = &"", hero_level: int = 1, tools: Array = [], owned: Array = []) -> SimState:
	var st := SimState.new()
	var data: DataRegistry = reg if reg != null else catalog()
	st.bal = bal if bal != null else balance()
	# the run owns its copy of the tables it reads, so the published registry stays read-only
	# and a resumed or replayed run can be handed the same content it started with
	st.enemy_defs = data.enemies.duplicate()
	st.tower_defs = data.towers.duplicate()
	st.card_defs = data.cards.duplicate()
	st.run_def = data.runs.get(run_id) as RunDef
	st.threat_def = data.threat_for_tier(threat_tier)
	st.rng = SimRng.new(seed_value)
	st.stats = SimStats.new()
	st.stats.last = st.stats.snapshot()
	st.run_id = run_id
	st.threat_tier = threat_tier
	st.seed_value = seed_value
	st.difficulty = difficulty
	st.deck = deck.duplicate()
	st.owned = owned.duplicate()
	st.card_counts = CardMods.counts_of(st.deck)
	st.card_picks = {}
	st.card_levels = levels.duplicate()
	st.mods = CardMods.from_counts(st.card_counts, st.card_levels, data.cards, st.bal)
	st.helper_levels = {"dog": 0, "peon": 0}
	_apply_run(st, data)
	st.threat = ThreatMods.from_def(st.threat_def)
	st.corpse_x.resize(st.bal.corpse_memory)
	st.corpse_y.resize(st.bal.corpse_memory)
	st.corpse_kind.resize(st.bal.corpse_memory)
	st.corpse_live.resize(st.bal.corpse_memory)

	var p := SimState.PlayerState.new()
	p.x = st.bal.player_start_x
	p.y = st.bal.player_start_y
	p.sword_dmg = st.bal.sword_dmg
	p.bow_dmg = st.bal.bow_dmg
	p.speed = st.bal.player_speed
	p.coins = float(st.run_def.starting_coins) if st.run_def != null else 0.0
	st.hero = _hero_of(data, hero_id)
	st.hero_level = maxi(1, hero_level)
	# the loadout's power turns into enemy health here, once (bible 3.14, docs/META.md 3)
	st.pi = PowerIndex.compute(st.deck, st.card_levels, st.hero_level, st.card_defs, st.bal)
	st.m_t *= pow(st.pi, st.bal.pi_exponent)
	_apply_hero(st, p, st.hero)
	st.player = p
	# the hero's familiar, if it has one, exists from the first step
	HeroPerks.spawn_falcon(st)
	st.base_hp = st.bal.base_hp
	st.base_max = st.bal.base_hp
	st.castle_level = 1
	_apply_castle_cards(st)
	st.wave = 0
	st.wave_timer = st.bal.wave_first_delay

	for entry in st.pad_ring:
		var pad := SimState.PadState.new()
		pad.id = SimState.take_id(st)
		pad.kind = entry.kind_id()
		pad.tower_type = entry.tower_id
		pad.helper_kind = entry.helper_id()
		pad.x = entry.x
		pad.y = entry.y
		pad.list_cost = entry.cost
		pad.cost = Pads.cost_of(st, pad.list_cost)
		pad.unlock = entry.unlock
		pad.repeat = entry.repeat
		pad.repeat_cost_mult = entry.repeat_cost_mult
		st.pads.append(pad)

	st.tools_explicit = not tools.is_empty()
	Tools.fill_charges(st, data, tools)
	st.scratch_goal = SimState.PointState.new()
	Waves.update_unlocks(st)
	_place_starting_build(st)
	place_props(st)
	return st


## Puts a hero on a run that is already built (T9.1). A run picks its hero at create; this is
## for the tools that need a hero at a level without replaying a whole run, the screenshot and
## the bench. It is the same path create uses, so nothing about the hero is set twice.
static func set_hero(st: SimState, hero_id: StringName, level: int) -> void:
	st.hero = _hero_of(catalog(), hero_id)
	st.hero_level = maxi(1, level)
	# the hero's level is part of the power index, so the enemy health follows it
	var old_factor: float = pow(st.pi, st.bal.pi_exponent)
	st.pi = PowerIndex.compute(st.deck, st.card_levels, st.hero_level, st.card_defs, st.bal)
	st.m_t = st.m_t / old_factor * pow(st.pi, st.bal.pi_exponent)
	_apply_hero(st, st.player, st.hero)


## The hero a run plays (T9.1): the one asked for, else the start hero, which is the lowest
## unlock tier in the roster (the Rogue, at -1). Ties break on the id so a run does not depend
## on the order the registry happened to load.
static func _hero_of(data: DataRegistry, hero_id: StringName) -> HeroDef:
	if hero_id != &"" and data.heroes.has(hero_id):
		return data.heroes[hero_id] as HeroDef
	var best: HeroDef = null
	for key in data.heroes.keys():
		var h: HeroDef = data.heroes[key] as HeroDef
		if h == null:
			continue
		if best == null or h.unlock_tier < best.unlock_tier:
			best = h
		elif h.unlock_tier == best.unlock_tier and String(h.id) < String(best.id):
			best = h
	return best


## The hero's two weapon shapes and its reach, speed and magnet become the player's (T9.1).
## A run with no hero data falls back to the balance's single weapon pair, so the old tests and
## a registry without `data/heroes` still run.
static func _apply_hero(st: SimState, p: SimState.PlayerState, hero: HeroDef) -> void:
	if hero == null:
		p.sword_range = st.bal.sword_range
		p.bow_range = st.bal.bow_range
		p.sword_cd = st.bal.sword_cd
		p.bow_cd = st.bal.bow_cd
		p.magnet_radius = st.bal.player_magnet_range
		return
	p.hero_id = hero.id
	p.speed = hero.speed
	p.magnet_radius = hero.magnet_radius
	if hero.sword != null:
		p.sword_dmg = hero.sword.damage
		p.sword_range = hero.sword.range
		p.sword_cd = hero.sword.cooldown
		p.cleave_radius = hero.sword.cleave_radius
	if hero.alt != null:
		p.bow_dmg = hero.alt.damage
		p.bow_range = hero.alt.range
		p.bow_cd = hero.alt.cooldown


## The castle's own numbers, applied once at create: the tier's ceiling (Modifier.CASTLE, the
## Brittle Wall tier) and then the two castle cards (T8.1), `castle_max_hp` raises the castle's
## ceiling and `castle_heal` fills a share of it. All three are read here and nowhere else.
static func _apply_castle_cards(st: SimState) -> void:
	if st.threat.castle != 1.0:
		st.base_max = st.base_hp * st.threat.castle
		st.base_hp = st.base_max
	var extra: float = st.mods.get_field(&"castle_max_hp")
	var heal: float = st.mods.get_field(&"castle_heal")
	if extra == 0.0 and heal == 0.0:
		return
	st.base_max += extra
	st.base_hp = minf(st.base_max, st.base_hp + st.base_max * heal)


## The run's structure, copied out of its content so a step never touches a resource.
static func _apply_run(st: SimState, data: DataRegistry) -> void:
	var bal: Balance = st.bal
	var run: RunDef = st.run_def
	st.pad_ring = _pad_ring(data, run.pad_layout if run != null else &"")
	st.waves_total = bal.waves_per_run
	st.mini_boss_waves = bal.mini_boss_waves.duplicate()
	st.boss_wave = bal.boss_wave
	st.offer_waves = bal.offer_waves.duplicate()
	if run == null:
		push_error("sim: no run \"%s\" in data/runs; the run falls back to the balance defaults" % st.run_id)
	else:
		if run.waves > 0:
			st.waves_total = run.waves
		if not run.mini_boss_waves.is_empty():
			st.mini_boss_waves = run.mini_boss_waves.duplicate()
		if run.boss_wave > 0:
			st.boss_wave = run.boss_wave
		if not run.offer_waves.is_empty():
			st.offer_waves = run.offer_waves.duplicate()
		st.wild_offer = run.wild_offer
	st.m_t = 1.0
	st.boss_def = null
	if st.threat_def != null:
		st.m_t = st.threat_def.m_t
		st.boss_def = data.bosses.get(st.threat_def.boss) as BossDef
		if st.boss_def == null:
			push_error("sim: threat tier %d names boss \"%s\", which is not in data/bosses" % [st.threat_tier, st.threat_def.boss])
	else:
		push_error("sim: no ThreatDef for tier %d in data/threats" % st.threat_tier)


## The pads a run starts with already built (RunDef.starting_build): the first free plot of
## that tower type is paid off and completed, so the run opens with a tower instead of a
## blueprint. A run with an empty list starts on bare ground, which is every run today.
static func _place_starting_build(st: SimState) -> void:
	if st.run_def == null:
		return
	for tower_id in st.run_def.starting_build:
		var pad: SimState.PadState = null
		for candidate in st.pads:
			if candidate.active and not candidate.done and candidate.kind == &"build" and candidate.tower_type == tower_id:
				pad = candidate
				break
		if pad == null:
			push_error("sim: starting_build \"%s\" has no free plot of that tower in the pad ring" % tower_id)
			continue
		pad.paid = pad.cost
		PlayerSim.complete_pad(st, pad)


## Places the clearing's scenery: trees, rocks, stumps and logs, in the prototype's order and
## with the prototype's reserved areas. Random site 1 in ARCHITECTURE 7.3.
static func place_props(st: SimState) -> void:
	var bal: Balance = st.bal
	# reserved areas: the player's start, the pads, the towers' tables, the kennel and the hut
	var keep: Array = [{"x": bal.player_start_x, "y": bal.player_start_y, "r": bal.prop_keep_player}]
	for entry in st.pad_ring:
		var kind: StringName = entry.kind_id()
		keep.append({
			"x": entry.x,
			"y": entry.y,
			"r": bal.prop_keep_pad_tower if kind == &"build" else bal.prop_keep_pad_other,
		})
		var helper: StringName = entry.helper_id()
		if helper == &"dog":
			keep.append({"x": entry.x + bal.dog_home_offset_x, "y": entry.y, "r": bal.prop_keep_dog})
		elif helper == &"peon":
			keep.append({"x": entry.x + bal.peon_home_offset_x, "y": entry.y, "r": bal.prop_keep_peon})

	for kind_row in bal.prop_kinds:
		var models: Array = kind_row.models
		var count: int = kind_row.count
		for n in range(count):
			# a few attempts per item; if there is no room, it is skipped
			for tries in range(bal.prop_tries):
				var a: float = st.rng.next_float() * TAU
				var r0: float = kind_row.r0
				var r1: float = kind_row.r1
				var r: float = sqrt(r0 * r0 + st.rng.next_float() * (r1 * r1 - r0 * r0))
				var prop := SimState.PropState.new()
				prop.model = models[n % models.size()]
				prop.x = bal.base_x + cos(a) * r
				prop.y = bal.base_y + sin(a) * r
				prop.rot = st.rng.next_float() * TAU
				prop.scale = st.rng.next_range(kind_row.s0, kind_row.s1)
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
	# a card offer pauses the run until one is picked: the step is the only clock, and the
	# offer is part of the run, not a pause button on top of it (ARCHITECTURE 7.1)
	if st.offer_active:
		return
	st.t += dt
	Waves.update_waves(st, dt)
	PlayerSim.update_player(st, dt, dir_x, dir_y)
	Enemies.update_enemies(st, dt)
	Towers.update_buildings(st, dt)
	Projectiles.update_shots(st, dt)
	Drops.update_drops(st, dt)
	Helpers.update_helpers(st, dt)
	Tools.tick(st, dt)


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
		# The events alone are too coarse to be evidence: in the first ten seconds of a run
		# the only ones are the wave 1 announcement and its sound, so every seed hashed the
		# same and the test could not see a broken generator. The world goes in as well.
		h = (h * 31 + _world_hash(st)) & 0x7FFFFFFF
	h = (h * 31 + st.next_id_counter) & 0x7FFFFFFF
	return h


## A digest of what the run looks like this frame: wave, castle, player, and every live
## enemy's kind, position and health. Positions are quantised to a millimetre and health to a
## tenth, so this is a fingerprint of the state and not a bit-for-bit float comparison.
static func _world_hash(st: SimState) -> int:
	var h: int = (st.wave * 7919 + int(round(st.base_hp * 100.0))) & 0x7FFFFFFF
	h = (h * 31 + int(round(st.player.x * 1000.0))) & 0x7FFFFFFF
	h = (h * 31 + int(round(st.player.y * 1000.0))) & 0x7FFFFFFF
	h = (h * 31 + st.enemies.size()) & 0x7FFFFFFF
	for e in st.enemies:
		h = (h * 131 + String(e.kind).hash()) & 0x7FFFFFFF
		h = (h * 31 + int(round(e.x * 1000.0))) & 0x7FFFFFFF
		h = (h * 31 + int(round(e.y * 1000.0))) & 0x7FFFFFFF
		h = (h * 31 + int(round(e.hp * 10.0))) & 0x7FFFFFFF
	return h


## The pad ring a run builds on: the RunDef's pad_layout. A layout that is missing or
## unnamed falls back to the first ring by id, so the choice never depends on dictionary
## order, and the fallback is an error rather than a silent substitution (V7 requires the
## layout to resolve).
static func _pad_ring(data: DataRegistry, layout: StringName) -> Array:
	var ring := data.pads.get(layout) as PadDef
	if ring != null:
		return ring.pads
	var ids: Array[StringName] = data.ids("pads")
	if ids.is_empty():
		push_error("sim: no pad rings in data/pads; the run has nowhere to build")
		return []
	if layout != &"":
		push_error("sim: pad_layout \"%s\" is not in data/pads; falling back to \"%s\"" % [layout, ids[0]])
	ring = data.pads.get(ids[0]) as PadDef
	return ring.pads if ring != null else []
