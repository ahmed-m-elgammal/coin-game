extends RefCounted
## Shared run setup for the world tools: play a real run to a wave, put a big wave on screen,
## or clear the field down to the board. `world_shot.gd` and `perf_probe.gd` both use it, so
## the frame a screenshot shows and the frame a draw call is counted on are the same frame.
##
## Nothing here invents state: enemies come from `Waves.spawn_enemy` and the run advances
## through `Sim.step` with the bench's own autopilot, so a tool frame is a run the bench would
## recognise rather than a posed one.

const SEED := 2026


## A run advanced with the autopilot until `wave` has spawned, or the run ended.
static func play_to_wave(seed_value: int, wave: int) -> SimState:
	var st: SimState = Sim.create(seed_value)
	var steer := PackedFloat64Array([0.0, 0.0])
	var dt: float = Sim.step_dt(st)
	var guard := 0
	while st.wave < wave and not st.over and guard < 200000:
		SimAutopilot.steer(st, steer)
		Sim.step(st, dt, steer[0], steer[1])
		SimAutopilot.economy(st)
		SimAutopilot.resolve_offer(st)
		st.events.clear()
		guard += 1
	return st


## Advance the run in place by `seconds` of simulation, autopilot at the stick.
static func advance(st: SimState, seconds: float) -> void:
	var steer := PackedFloat64Array([0.0, 0.0])
	var dt: float = Sim.step_dt(st)
	var steps: int = int(seconds / dt)
	for i in range(steps):
		SimAutopilot.steer(st, steer)
		Sim.step(st, dt, steer[0], steer[1])
		SimAutopilot.economy(st)
		SimAutopilot.resolve_offer(st)
		st.events.clear()


## The built board with the field cleared: the player back at the start, the enemies and the
## loose coins gone. A screenshot of what E5 built, not of what a wave is doing to it.
static func clean_board(st: SimState) -> void:
	for e in st.enemies:
		st.release_enemy(e)
	st.enemies.clear()
	for c in st.drops:
		st.release_drop(c)
	st.drops.clear()
	st.spawn_left = 0
	st.player.x = st.bal.player_start_x
	st.player.y = st.bal.player_start_y
	st.player.coins = maxf(st.player.coins, 120.0)
	st.events.clear()


## Enemies on a ring inside the view, so a 90 character frame is actually 90 characters on
## screen. Spawned through the simulation's own spawner, so every record is a real one.
## `spread` widens the ring past the view, which is the frame a wave marching in makes: some
## of it on screen, some still off.
static func spawn_ring(st: SimState, count: int, spread: float = 1.0) -> void:
	var bal: Balance = st.bal
	for i in range(count):
		var e: SimState.EnemyState = Waves.spawn_enemy(st)
		var a: float = PI * 2.0 * float(i) / float(maxi(1, count))
		var r: float = (5.0 + 2.6 * float(i % 3) / 2.0) * spread
		e.x = bal.base_x + cos(a) * r
		e.y = bal.base_y + sin(a) * r
	# the spawner drew from the run's generator, so the wave bookkeeping stays honest
	st.events.clear()
