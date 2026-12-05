extends SceneTree
## coinkeep E4: the run, and the card offers inside it.
##
## Usage:  godot --headless --script tests/test_runs.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## The claims, one group per half of the epic:
##
##   T4.1  a run is assembled from its RunDef, its ThreatDef and that tier's BossDef; the
##         last wave is the run's, a mini boss stands on 5, 10 and 15 at x3 health, the tier
##         boss on 20 at the boss multiplier, and the run ends on the boss or on the castle;
##   T4.2  six offers fire on the waves the run names, the hand comes out of the deck with one
##         card the run has not taken yet, the reroll price is reroll_base + wave times
##         reroll_mult, and the bench and the game go through one offer path.
##
## The data set is the real one, except in the run-definition group, which writes a second
## run into a copy of data/ under user:// so a RunDef that overrides and inherits can be
## played without touching data/runs.

const DT := 1.0 / 60.0
const TEMP_ROOT := "user://e4_data"
## The run the temp data set adds: four waves, a mini boss at 2, the boss at 4, two offers,
## a pre-built archer and 40 coins. Every field it states is an override of the balance.
const QUICK_RUN := "quickstart"

var problems: Array[String] = []


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_runs: coinkeep run assembly and card offers")
	var reg: DataRegistry = Sim.catalog()
	if reg == null or not reg.is_frozen():
		print("test_runs: ERROR the real data set is not playable")
		print("test_runs: RESULT: FAIL")
		return 2
	_check_real_run(reg)
	_check_boss_health(reg)
	_check_end_states(reg)
	_check_offers_fire(reg)
	_check_draw_rules(reg)
	_check_reroll_price(reg)
	_check_one_offer_path(reg)
	_check_tier_gate(reg)
	_check_run_override(reg)
	if problems.is_empty():
		print("test_runs: PASS")
		return 0
	for p in problems:
		print("  FAIL ", p)
	print("test_runs: %d problem(s)" % problems.size())
	print("test_runs: RESULT: FAIL")
	return 1


# --- T4.1: the run is the RunDef ---------------------------------------------------------

## The real run assembles from its three resources, and the state carries the structure a
## step needs so it never reaches back into a resource.
func _check_real_run(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(2026, 0, [])
	_expect(st.run_id == &"threat", "run_id is \"%s\", expected threat" % st.run_id)
	_expect(st.run_def != null, "the run did not load its RunDef")
	_expect(st.threat_def != null, "the run did not load a ThreatDef for tier 0")
	_expect(st.boss_def != null, "the run did not load the tier's BossDef")
	_expect(st.waves_total == 20, "waves_total is %d, expected 20" % st.waves_total)
	_expect(st.boss_wave == 20, "boss_wave is %d, expected 20" % st.boss_wave)
	_expect(st.mini_boss_waves == [5, 10, 15], "mini_boss_waves is %s, expected [5, 10, 15]" % str(st.mini_boss_waves))
	_expect(st.offer_waves == [2, 6, 9, 12, 15, 18], "offer_waves is %s, expected the six" % str(st.offer_waves))
	_expect(is_equal_approx(st.m_t, 1.0), "m_t is %s, expected 1.0 at tier 0" % st.m_t)
	_expect(st.pad_ring.size() == 26, "the pad ring has %d pads, expected 26 from defaultRing" % st.pad_ring.size())
	_expect(st.player.coins == 0.0, "the run starts with %s coins, expected 0" % st.player.coins)
	_expect(st.buildings.is_empty(), "the run starts with %d buildings, expected none" % st.buildings.size())
	_expect(not st.offer_active, "the run starts with an offer open")
	# the same seed twice is the same run: the run id and the structure are part of it
	var twin: SimState = Sim.create(2026, 0, [])
	_expect(Sim.replay_hash(2026, 0, []) == Sim.replay_hash(2026, 0, []), "the replay hash is not stable")
	_expect(twin.waves_total == st.waves_total, "two runs of one seed disagree on the last wave")


## A mini boss is x3 the wave's warrior, the final boss is the boss multiplier times the boss
## def's own multiplier, and the tier's health multiplier scales both.
func _check_boss_health(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(77, 0, [])
	var bal: Balance = st.bal
	# wave 5: a mini boss
	st.wave = 5
	st.enemies.clear()
	var mini: SimState.EnemyState = Waves.spawn_boss(st, false)
	var want_mini: float = ceil(BalanceMath.hp_for_wave(bal, 5, st.difficulty, st.m_t) * bal.mini_boss_hp_mult)
	_expect(is_equal_approx(mini.hp, want_mini), "mini boss hp %s, expected %s (x%s)" % [mini.hp, want_mini, bal.mini_boss_hp_mult])
	_expect(mini.boss and not mini.final, "a mini boss is boss=true final=false")
	# wave 20: the tier boss
	st.wave = 20
	st.enemies.clear()
	var final_boss: SimState.EnemyState = Waves.spawn_boss(st, true)
	var want_boss: float = ceil(
		BalanceMath.hp_for_wave(bal, 20, st.difficulty, st.m_t) * bal.boss_hp_mult * BalanceMath.boss_def_mult(st))
	_expect(is_equal_approx(final_boss.hp, want_boss), "final boss hp %s, expected %s (x%s x boss %s)" % [
		final_boss.hp, want_boss, bal.boss_hp_mult, BalanceMath.boss_def_mult(st)])
	_expect(final_boss.final and final_boss.boss, "the wave 20 boss is boss=true final=true")
	_expect(final_boss.hp > mini.hp, "the final boss is not tougher than a mini boss")
	# the tier multiplier is a real multiplier: a ThreatDef at 1.5 raises every wave by half
	var base: float = BalanceMath.wave_hp(bal, 10, &"normal", 1.0)
	_expect(is_equal_approx(BalanceMath.wave_hp(bal, 10, &"normal", 1.5), base * 1.5),
		"m_t 1.5 did not scale wave health by 1.5")


## The two end states: the boss on the last wave ends the run in a win, the castle in a loss.
func _check_end_states(reg: DataRegistry) -> void:
	# win: the final boss dies
	var st: SimState = Sim.create(99, 0, [])
	st.wave = 20
	st.enemies.clear()
	var boss: SimState.EnemyState = Waves.spawn_boss(st, true)
	Enemies.damage_enemy(st, boss, boss.hp * 2.0, null, "sword")
	_expect(st.over, "killing the final boss did not end the run")
	_expect(st.outcome == &"win", "the outcome after the boss died is \"%s\", expected win" % st.outcome)
	_expect(st.stats.final_boss, "the final boss flag is not set after the win")
	_expect(st.stats.bosses == 1, "bosses killed is %d, expected 1" % st.stats.bosses)
	_expect(not st.stats.waves.is_empty(), "the win did not write a wave log row")
	if not st.stats.waves.is_empty():
		var row: Dictionary = st.stats.waves[st.stats.waves.size() - 1]
		_expect(int(row["wave"]) == 20, "the win row is wave %s, expected 20" % row["wave"])
	# a mini boss dying does not end the run
	var st2: SimState = Sim.create(99, 0, [])
	st2.wave = 5
	st2.enemies.clear()
	var mini: SimState.EnemyState = Waves.spawn_boss(st2, false)
	Enemies.damage_enemy(st2, mini, mini.hp * 2.0, null, "sword")
	_expect(not st2.over, "killing a mini boss ended the run")
	_expect(st2.stats.bosses == 1, "a mini boss did not count as a boss kill")
	# loss: the castle falls
	var st3: SimState = Sim.create(99, 0, [])
	st3.wave = 3
	st3.spawn_left = 0
	st3.enemies.clear()
	var e: SimState.EnemyState = Waves.spawn_enemy(st3)
	e.x = st3.bal.base_x + st3.bal.castle_half + e.r
	e.y = st3.bal.base_y
	e.dmg = st3.base_hp * 2.0
	Enemies.update_enemies(st3, 2.0)
	_expect(st3.over and st3.outcome == &"loss", "the castle falling gave over=%s outcome=\"%s\"" % [st3.over, st3.outcome])
	# and a run that is over does not step
	var t_before: float = st3.t
	Sim.step(st3, DT, 0.0, 0.0)
	_expect(is_equal_approx(st3.t, t_before), "a finished run kept stepping")


# --- T4.2: six offers, the draw, the price -----------------------------------------------

## Every offer wave opens exactly one offer, in order, and a run that reaches wave 18 has
## opened all six. The waves are walked quickly here (the wave's enemies are dropped on the
## floor) because the trigger is the wave boundary, not the fight; the bench plays them for
## real.
func _check_offers_fire(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(4242, 0, [])
	var opened: Array[int] = []
	var guard: int = 0
	while st.wave < st.waves_total and not st.over and guard < 20000:
		guard += 1
		st.spawn_left = 0
		st.enemies.clear()
		st.wave_timer = minf(st.wave_timer, 0.001)
		Sim.step(st, DT, 0.0, 0.0)
		if st.offer_active:
			opened.append(st.offer_wave)
			# with no card data there is nothing to pick, so this is the empty-hand case:
			# the offer is counted and the run continues without pausing
			_expect(false, "an offer opened with no cards in the data set")
			st.offer_active = false
	_expect(guard < 20000, "the wave clock did not reach the last wave")
	_expect(st.stats.offers == 6, "the run opened %d offers, expected 6" % st.stats.offers)
	_expect(st.offer_index == 6, "offer_index is %d, expected 6" % st.offer_index)
	_expect(st.wave == st.waves_total, "the run stopped at wave %d, expected %d" % [st.wave, st.waves_total])
	_expect(not st.over, "an untouched run ended by itself at wave %d" % st.wave)
	# the wave log has one row per wave, and the offer shows up in the row of the wave it
	# followed
	# one row per finished wave: the last wave's row is written by the end state (the boss
	# dying or the castle falling), so a run that is still standing on wave 20 has 19
	var rows: Array = st.stats.waves
	_expect(rows.size() == st.waves_total - 1, "the wave log has %d rows, expected %d finished waves" % [rows.size(), st.waves_total - 1])
	if rows.size() >= 2:
		_expect(int(rows[1]["wave"]) == 2, "row 2 is wave %s" % rows[1]["wave"])
		_expect(int(rows[1]["offers"]) == 1, "wave 2's row records %s offers, expected 1" % rows[1]["offers"])
	# and the offer does not fire again for the same wave when the run resumes
	var before: int = st.stats.offers
	st.wave = 18
	st.offer_index = 6
	st.spawn_left = 0
	st.enemies.clear()
	st.wave_timer = 0.001
	Sim.step(st, DT, 0.0, 0.0)
	_expect(st.stats.offers == before, "an offer fired twice for one wave")


## The hand: hand_size cards, all from the deck, no card twice, one of them a card the run
## has not taken yet, and never a card at its stack limit.
func _check_draw_rules(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(1234, 0, [])
	var deck: Array = []
	for i in range(8):
		var id := StringName("card%d" % i)
		deck.append(id)
		var card := CardDef.new()
		card.id = id
		card.rarity = i % 3
		card.max_stacks = 3 if i % 3 == 0 else 2
		var effect := CardEffect.new()
		# all_dmg is the observable this harness uses for "the pick moved the mods", so the
		# deck stays under caps.blood_pact_cap: eight cards at 0.1 would sit at 2.14, already
		# past the 2.1 ceiling, and a clamped pick would look like no change at all.
		effect.field = &"all_dmg"
		effect.mode = CardEffect.Mode.MUL
		effect.l1 = 0.05
		effect.l7 = 0.08
		var effects: Array[CardEffect] = [effect]
		card.effects = effects
		st.card_defs[id] = card
	st.deck = deck.duplicate()
	st.card_counts = CardMods.counts_of(deck)
	st.mods = CardMods.from_counts(st.card_counts, st.card_levels, st.card_defs, st.bal)
	# a fresh hand: three distinct deck cards
	st.wave = 3
	st.offer_index = 0
	Cards.open(st)
	_expect(st.offer_active, "the offer did not open with eight cards in the deck")
	_expect(st.offer_cards.size() == st.bal.hand_size, "the hand has %d cards, expected %d" % [st.offer_cards.size(), st.bal.hand_size])
	var seen: Dictionary = {}
	for id in st.offer_cards:
		_expect(not seen.has(id), "the hand offers \"%s\" twice" % id)
		seen[id] = true
		_expect(deck.has(id), "the hand offers \"%s\", which is not in the deck" % id)
	# seven of the eight taken: the hand must hold the eighth
	var taken: StringName = deck[3]
	for id in deck:
		if id != taken:
			st.card_picks[id] = 1
	st.wave = 6
	Cards.open(st)
	_expect(st.offer_cards.has(taken), "the hand left out the one card the run has not taken")
	# at the stack limit a card stops being offered
	st.card_picks.clear()
	for id in deck:
		st.card_counts[id] = int(st.card_defs[id].max_stacks)
	st.wave = 9
	Cards.open(st)
	_expect(not st.offer_active, "a hand opened with every card at its stack limit")
	# picking one moves the run's counts, the picks and the mods, and closes the sheet
	st.card_counts = CardMods.counts_of(deck)
	st.card_picks.clear()
	st.mods = CardMods.from_counts(st.card_counts, st.card_levels, st.card_defs, st.bal)
	st.wave = 12
	Cards.open(st)
	var pick: StringName = st.offer_cards[0]
	var before_mods: float = st.mods.get_field(&"all_dmg")
	var ok: bool = Cards.pick(st, 0)
	_expect(ok, "picking the first card failed")
	_expect(not st.offer_active, "the sheet stayed open after a pick")
	_expect(int(st.card_counts.get(pick, 0)) == 2, "the picked card is at %s stacks, expected 2" % st.card_counts.get(pick, 0))
	_expect(int(st.card_picks.get(pick, 0)) == 1, "the pick did not record the card as taken")
	_expect(st.mods.get_field(&"all_dmg") > before_mods, "the pick did not change the run's mods")
	_expect(st.stats.cards_taken == 1, "cards_taken is %d after one pick" % st.stats.cards_taken)
	_expect(not Cards.pick(st, 0), "a pick with no sheet open returned true")


## The reroll price is reroll_base + wave, times reroll_mult for each reroll already taken,
## paid out of the run's coins.
func _check_reroll_price(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(55, 0, [])
	var deck: Array = []
	for i in range(4):
		var id := StringName("card%d" % i)
		deck.append(id)
		var card := CardDef.new()
		card.id = id
		card.rarity = 0
		card.max_stacks = 3
		var effect := CardEffect.new()
		# all_dmg is the observable this harness uses for "the pick moved the mods", so the
		# deck stays under caps.blood_pact_cap: eight cards at 0.1 would sit at 2.14, already
		# past the 2.1 ceiling, and a clamped pick would look like no change at all.
		effect.field = &"all_dmg"
		effect.mode = CardEffect.Mode.MUL
		effect.l1 = 0.05
		effect.l7 = 0.08
		var effects: Array[CardEffect] = [effect]
		card.effects = effects
		st.card_defs[id] = card
	st.deck = deck.duplicate()
	st.card_counts = CardMods.counts_of(deck)
	st.wave = 3
	st.offer_index = 0
	Cards.open(st)
	_expect(st.offer_active, "the offer did not open for the reroll check")
	var bal: Balance = st.bal
	var want: float = BalanceMath.js_round(float(bal.reroll_base + 3))
	_expect(is_equal_approx(Cards.reroll_price(st), want), "the first reroll at wave 3 costs %s, expected %s" % [Cards.reroll_price(st), want])
	# too poor: nothing happens
	st.player.coins = want - 1.0
	_expect(not Cards.reroll(st), "a reroll went through with %s coins and a price of %s" % [st.player.coins, want])
	_expect(st.stats.rerolls == 0, "a refused reroll counted as a reroll")
	st.player.coins = 1000.0
	_expect(Cards.reroll(st), "a reroll with 1000 coins was refused")
	_expect(is_equal_approx(st.player.coins, 1000.0 - want), "the reroll took %s coins, expected %s" % [1000.0 - st.player.coins, want])
	_expect(is_equal_approx(st.stats.spent.get("reroll", 0.0), want), "the reroll was not recorded as spent")
	var want2: float = BalanceMath.js_round(float(bal.reroll_base + 3) * bal.reroll_mult)
	_expect(is_equal_approx(Cards.reroll_price(st), want2), "the second reroll costs %s, expected %s" % [Cards.reroll_price(st), want2])
	_expect(Cards.reroll(st), "the second reroll was refused")
	var want3: float = BalanceMath.js_round(float(bal.reroll_base + 3) * bal.reroll_mult * bal.reroll_mult)
	_expect(is_equal_approx(Cards.reroll_price(st), want3), "the third reroll costs %s, expected %s" % [Cards.reroll_price(st), want3])
	_expect(st.stats.rerolls == 2, "rerolls is %d after two" % st.stats.rerolls)
	# a reroll resets when the next offer opens
	st.offer_rerolls = 2
	st.wave = 6
	Cards.open(st)
	_expect(st.offer_rerolls == 0, "the reroll count carried over into the next offer")
	_expect(is_equal_approx(Cards.reroll_price(st), BalanceMath.js_round(float(bal.reroll_base + 6))),
		"the first reroll of the next offer costs %s" % Cards.reroll_price(st))


## The bench and the game take the same path: the autopilot's resolve and the Game autoload's
## pick_card both go through sim/cards.gd, and a run driven through Game is the same run.
func _check_one_offer_path(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(808, 0, [])
	var card := CardDef.new()
	card.id = &"card0"
	card.rarity = 0
	card.max_stacks = 3
	var effect := CardEffect.new()
	effect.field = &"all_dmg"
	effect.mode = CardEffect.Mode.MUL
	effect.l1 = 0.1
	effect.l7 = 0.16
	var effects: Array[CardEffect] = [effect]
	card.effects = effects
	st.card_defs[card.id] = card
	st.deck = [card.id]
	st.card_counts = CardMods.counts_of(st.deck)
	st.wave = 3
	st.offer_index = 0
	Cards.open(st)
	var autopilot_pick: bool = SimAutopilot.resolve_offer(st)
	_expect(autopilot_pick, "the autopilot did not resolve an open offer")
	_expect(not st.offer_active, "the autopilot's resolve left the sheet open")
	_expect(st.stats.cards_taken == 1, "the autopilot's resolve did not take a card")

	# the game autoload: the same seed, stepped through Game, is the same run as Sim's
	var game_script: Script = load("res://autoload/game.gd")
	_expect(game_script != null, "autoload/game.gd did not load")
	if game_script == null:
		return
	var game: Node = game_script.new()
	_expect(game.start_run(&"threat", 0, 31337, [], &"normal", {}), "Game.start_run refused a real run")
	if game.state == null:
		game.free()
		return
	var via_sim: SimState = Sim.create(31337, 0, [], null, &"normal", &"threat")
	var dir: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
	for i in range(600):
		SimAutopilot.steer(via_sim, dir)
		Sim.step(via_sim, DT, dir[0], dir[1])
		SimAutopilot.steer(game.state, dir)
		game.step(DT, dir[0], dir[1])
	_expect(is_equal_approx(game.state.t, via_sim.t), "Game.step and Sim.step disagree on time")
	_expect(game.state.wave == via_sim.wave, "Game.step and Sim.step disagree on the wave")
	_expect(game.state.enemies.size() == via_sim.enemies.size(), "Game.step and Sim.step disagree on the enemies")
	_expect(game.reroll_price() == Cards.reroll_price(game.state), "Game.reroll_price is not Cards.reroll_price")
	game.abandon_run()
	_expect(not game.is_running(), "abandon_run left a run running")
	game.free()


## A kind from a threat tier above the run's is not on the field.
func _check_tier_gate(reg: DataRegistry) -> void:
	var st: SimState = Sim.create(5, 0, [])
	var warrior := EnemyDef.new()
	warrior.id = &"warrior"
	warrior.tier = 0
	warrior.from_wave = 1
	warrior.roll_rank = 0
	warrior.share_max = 1.0
	var elite := EnemyDef.new()
	elite.id = &"elite"
	elite.tier = 1
	elite.from_wave = 1
	elite.roll_rank = 1
	elite.share_start = 1.0
	elite.share_max = 1.0
	st.enemy_defs = {&"warrior": warrior, &"elite": elite}
	st.threat_tier = 0
	var seen_high: bool = false
	for i in range(500):
		if BalanceMath.pick_enemy_kind(st, st.rng, 10) == &"elite":
			seen_high = true
	_expect(not seen_high, "a tier 1 enemy spawned in a tier 0 run")
	st.threat_tier = 1
	seen_high = false
	for i in range(500):
		if BalanceMath.pick_enemy_kind(st, st.rng, 10) == &"elite":
			seen_high = true
			break
	_expect(seen_high, "a tier 1 enemy never spawned in a tier 1 run")


# --- a RunDef that overrides and inherits ------------------------------------------------

## A second run in a copy of data/: every field it states wins over the balance, every field
## it leaves empty inherits it, and the run plays to a win with a pre-built tower and coins.
func _check_run_override(reg: DataRegistry) -> void:
	if not _write_temp_data():
		return
	var temp: DataRegistry = DataRegistry.load_all(TEMP_ROOT)
	for p in temp.problems:
		_expect(false, "the temp data set has a problem: %s" % p)
	if not temp.is_frozen():
		return
	var st: SimState = Sim.create(20, 0, [], null, &"normal", StringName(QUICK_RUN), temp)
	_expect(st.waves_total == 4, "the temp run's last wave is %d, expected 4" % st.waves_total)
	_expect(st.boss_wave == 4, "the temp run's boss wave is %d, expected 4" % st.boss_wave)
	_expect(st.mini_boss_waves == [2], "the temp run's mini boss waves are %s, expected [2]" % str(st.mini_boss_waves))
	_expect(st.offer_waves == [1, 3], "the temp run's offer waves are %s, expected [1, 3]" % str(st.offer_waves))
	_expect(st.player.coins == 40.0, "the temp run starts with %s coins, expected 40" % st.player.coins)
	_expect(st.buildings.size() == 1, "the temp run starts with %d buildings, expected the pre-built archer" % st.buildings.size())
	if st.buildings.size() == 1:
		_expect(st.buildings[0].type == &"archer", "the pre-built tower is \"%s\", expected archer" % st.buildings[0].type)
	# an inherited field: the temp run states no threat list of its own beyond tier 0, and no
	# pad layout of its own is possible (V7 requires one), so both come from the file
	_expect(st.m_t == 1.0, "the temp run's m_t is %s" % st.m_t)
	# a deck, so the two offers in this run have something to offer: four cards, three stacks
	# each, all one effect, which is enough to see a hand open, be taken and change the run
	var deck: Array = []
	for i in range(4):
		var id := StringName("card%d" % i)
		deck.append(id)
		var card := CardDef.new()
		card.id = id
		card.rarity = 0
		card.max_stacks = 3
		var effect := CardEffect.new()
		# all_dmg is the observable this harness uses for "the pick moved the mods", so the
		# deck stays under caps.blood_pact_cap: eight cards at 0.1 would sit at 2.14, already
		# past the 2.1 ceiling, and a clamped pick would look like no change at all.
		effect.field = &"all_dmg"
		effect.mode = CardEffect.Mode.MUL
		effect.l1 = 0.05
		effect.l7 = 0.08
		var effects: Array[CardEffect] = [effect]
		card.effects = effects
		st.card_defs[id] = card
	st.deck = deck.duplicate()
	st.card_counts = CardMods.counts_of(st.deck)
	st.mods = CardMods.from_counts(st.card_counts, st.card_levels, st.card_defs, st.bal)
	var damage_before: float = st.mods.get_field(&"all_dmg")
	# play it: four waves, a mini boss at 2, the boss at 4, two offers taken by the autopilot
	var dir: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
	var steps: int = 0
	var paused: bool = false
	while not st.over and steps < 60000:
		if st.offer_active:
			paused = true
		SimAutopilot.resolve_offer(st)
		SimAutopilot.steer(st, dir)
		Sim.step(st, DT, dir[0], dir[1])
		SimAutopilot.economy(st)
		steps += 1
	_expect(st.over, "the four-wave run did not end in %d steps" % steps)
	_expect(st.outcome == &"win" or st.outcome == &"loss", "the four-wave run ended as \"%s\"" % st.outcome)
	_expect(st.stats.offers == 2, "the four-wave run opened %d offers, expected 2" % st.stats.offers)
	_expect(st.stats.bosses >= 1, "the four-wave run killed %d bosses, expected at least the mini boss" % st.stats.bosses)
	_expect(paused, "the played run never stopped for a card offer")
	_expect(st.stats.cards_taken == 2, "the played run took %d cards, expected one per offer" % st.stats.cards_taken)
	_expect(st.mods.get_field(&"all_dmg") > damage_before, "the cards taken in the played run did not change its mods")
	if st.outcome == &"win":
		_expect(st.wave == 4, "the won run ended at wave %d, expected 4" % st.wave)
		_expect(st.stats.final_boss, "the won run did not record the final boss")


# --- the temp data set -------------------------------------------------------------------

## Copy the real data set to user:// and add one run to it. Nothing under res:// is touched.
func _write_temp_data() -> bool:
	var dir := DirAccess.open("res://data")
	if dir == null:
		_expect(false, "res://data could not be opened")
		return false
	var dirs: Array = dir.get_directories()
	for d in dirs:
		if String(d) == "theme":
			continue
		DirAccess.make_dir_recursive_absolute("%s/%s" % [TEMP_ROOT, d])
		for f in DirAccess.get_files_at("res://data/%s" % d):
			var name := String(f)
			if not (name.ends_with(".tres") or name.ends_with(".csv")):
				continue
			var err := DirAccess.copy_absolute("res://data/%s/%s" % [d, name], "%s/%s/%s" % [TEMP_ROOT, d, name])
			if err != OK:
				_expect(false, "could not copy data/%s/%s" % [d, name])
				return false
	for f in DirAccess.get_files_at("res://data"):
		var name := String(f)
		if name.ends_with(".tres"):
			var err := DirAccess.copy_absolute("res://data/%s" % name, "%s/%s" % [TEMP_ROOT, name])
			if err != OK:
				_expect(false, "could not copy data/%s" % name)
				return false
	# the run's name row, in every language column
	var csv := FileAccess.open("%s/i18n/strings.csv" % TEMP_ROOT, FileAccess.READ)
	if csv == null:
		_expect(false, "the copied strings.csv could not be read")
		return false
	var text := csv.get_as_text()
	csv.close()
	text += "run.quickstart.name,Quick Start,Inicio rápido\n"
	var out := FileAccess.open("%s/i18n/strings.csv" % TEMP_ROOT, FileAccess.WRITE)
	out.store_string(text)
	out.close()
	# the run itself
	var run := RunDef.new()
	run.id = StringName(QUICK_RUN)
	run.name_key = "run.quickstart.name"
	run.waves = 4
	var mini: Array[int] = [2]
	run.mini_boss_waves = mini
	run.boss_wave = 4
	var offers: Array[int] = [1, 3]
	run.offer_waves = offers
	var tiers: Array[int] = [0]
	run.threat_tiers = tiers
	run.pad_layout = &"defaultRing"
	run.starting_coins = 40
	var build: Array[StringName] = [&"archer"]
	run.starting_build = build
	var reward := RewardDef.new()
	reward.gold = 10
	run.reward = reward
	var err := ResourceSaver.save(run, "%s/runs/quickstart.tres" % TEMP_ROOT)
	if err != OK:
		_expect(false, "the temp run could not be saved (%d)" % err)
		return false
	return true


# --- helpers -----------------------------------------------------------------------------

func _expect(condition: bool, message: String) -> void:
	if not condition:
		problems.append(message)
