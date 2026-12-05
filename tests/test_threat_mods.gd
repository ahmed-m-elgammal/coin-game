extends SceneTree
## test_threat_mods: every threat modifier kind reaches the run, through one consumer each.
##
## The ten kinds of `Modifier` are authored data on a `ThreatDef` (ARCHITECTURE 5.10). This
## test writes a data set under `user://` with one tier per kind, so a kind is played against
## real content instead of a hand-built record, and then checks the number that kind owns. It
## also checks the neutral case: a tier with no modifiers leaves every number where it was, so
## tier 0 keeps playing exactly as it did (which is what test_sim_timeline and
## test_determinism hold bit for bit).

const TEMP_ROOT := "user://t11_data"
const BAD_ROOT := "user://t11_bad_data"
const RUN_ID := &"threat"
const BOSS_SCENE := "res://assets/models/bosses/boss_skeleton_warlord.tscn"
## The temp tiers are the ladder's own names, so an id is camelCase and its file is the
## snake_case of it (V1) and no name key collides with the real data (V18).
const BOSS_IDS := ["bossAlpha", "bossBravo", "bossCharlie", "bossDelta", "bossEcho",
	"bossFoxtrot", "bossGolf", "bossHotel", "bossIndia", "bossJuliet"]
## The tier each kind lives at in the temp data set, so a failure names the tier as well.
const TIER_LOOT := 1
const TIER_HP := 2
const TIER_COUNT := 3
const TIER_SPEED := 4
const TIER_CASTLE := 5
const TIER_COST := 6
const TIER_MAGE := 7
const TIER_ELITE := 8
const TIER_OFFERS := 9
const TIER_BOSS := 10

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_threat_mods: the threat tier's modifiers")
	if not _write_data(TEMP_ROOT, false):
		print("test_threat_mods: RESULT: FAIL")
		return 1
	var reg := DataRegistry.load_all(TEMP_ROOT)
	for p in reg.problems:
		_expect(false, "the temp data set has a problem: %s" % p)
	var validated := DataValidator.validate(reg)
	for p in validated["problems"]:
		_expect(false, "the temp data set fails validation: %s" % p)
	_check_neutral(reg)
	_check_loot(reg)
	_check_hp(reg)
	_check_count(reg)
	_check_speed(reg)
	_check_castle(reg)
	_check_cost(reg)
	_check_mage(reg)
	_check_elite(reg)
	_check_offers(reg)
	_check_boss(reg)
	_check_clear_heal(reg)
	_check_castle_damage(reg)
	_check_bad_tier()
	print("test_threat_mods: %d checks, %d failures" % [checks, failures])
	print("test_threat_mods: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	return 0 if failures == 0 else 1


# --- the kinds ------------------------------------------------------------------------

## A tier with nothing on it: every field neutral, so a run at that tier is the run the game
## had before modifiers existed.
func _check_neutral(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, 0)
	var t: ThreatMods = st.threat
	_expect(t.loot == 1.0, "tier 0 loot is %s, expected 1.0" % t.loot)
	_expect(t.hp == 1.0, "tier 0 hp is %s, expected 1.0" % t.hp)
	_expect(t.count == 1.0, "tier 0 count is %s, expected 1.0" % t.count)
	_expect(t.speed == 1.0, "tier 0 speed is %s, expected 1.0" % t.speed)
	_expect(t.castle == 1.0, "tier 0 castle is %s, expected 1.0" % t.castle)
	_expect(t.cost == 1.0, "tier 0 cost is %s, expected 1.0" % t.cost)
	_expect(t.boss_hp == 1.0, "tier 0 boss is %s, expected 1.0" % t.boss_hp)
	_expect(t.mage_share == 1.0 and t.mage_target == &"", "tier 0 states a mage modifier")
	_expect(t.offer_hand == 0, "tier 0 states its own hand of %d" % t.offer_hand)
	_expect(t.offer_reroll == 1.0, "tier 0 reroll multiplier is %s, expected 1.0" % t.offer_reroll)
	_expect(t.clear_heal == 1.0 and t.castle_damage == 1.0, "tier 0 changes the clear heal or the castle damage")
	_expect(t.elite_waves.is_empty(), "tier 0 fields an elite escort")
	_expect(near(Waves.count_mult(st), st.mods.enemy_count()), "tier 0 count multiplier is not the deck's own")
	_expect(near(st.base_max, st.bal.base_hp), "tier 0 castle is %s, expected %s" % [st.base_max, st.bal.base_hp])
	_expect(near(Pads.cost_of(st, 100.0), 100.0), "tier 0 prices a 100 plot at %s" % Pads.cost_of(st, 100.0))


## Lean Pockets: loot -10%. What a kill is worth is the one number the tier cuts.
func _check_loot(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_LOOT)
	var plain: SimState = _run_at(reg, 0)
	# wave 10 rather than wave 1: a 10% cut of a wave 1 kill rounds back to the same coin
	st.wave = 10
	plain.wave = 10
	var cut: SimState.EnemyState = Waves.spawn_enemy(st, &"warrior")
	var whole: SimState.EnemyState = Waves.spawn_enemy(plain, &"warrior")
	var base: float = BalanceMath.value_for_wave(st.bal, 10, st.difficulty)
	_expect(near(cut.value, maxf(1.0, BalanceMath.js_round(base * 0.9))), "loot -10%% pays %s, expected %s" % [cut.value, base * 0.9])
	_expect(cut.value < whole.value, "loot -10%% pays %s, the same tier pays %s" % [cut.value, whole.value])


## Thick Hides: enemy health +10%, on top of the tier's own M_t.
func _check_hp(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_HP)
	var e: SimState.EnemyState = Waves.spawn_enemy(st, &"warrior")
	var want: float = maxf(1.0, BalanceMath.js_round(BalanceMath.hp_for_wave(st.bal, 1, st.difficulty, st.m_t) * 1.1))
	_expect(near(e.hp, want), "health +10%% gives %s, expected %s" % [e.hp, want])


## Swarm: count +20%. The wave holds a fifth more bodies than the same wave with no modifier,
## and the deck's own multiplier is still under its cap underneath.
func _check_count(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_COUNT)
	var plain: SimState = _run_at(reg, 0)
	_expect(near(Waves.count_mult(st), st.mods.enemy_count() * 1.2), "count multiplier is %s, expected %s" % [Waves.count_mult(st), st.mods.enemy_count() * 1.2])
	var want: int = int(BalanceMath.js_round(float(BalanceMath.wave_count(st.bal, 1, st.difficulty)) * Waves.count_mult(st)))
	st.wave_timer = 0.0
	Waves.update_waves(st, 0.016)
	# the step that opens a wave also spawns its first body, so one is on the field already
	_expect(st.spawn_left == want - 1, "wave 1 holds %d, expected %d" % [st.spawn_left + 1, want])
	plain.wave_timer = 0.0
	Waves.update_waves(plain, 0.016)
	_expect(st.spawn_left > plain.spawn_left, "count +20%% holds %d, no modifier holds %d" % [st.spawn_left + 1, plain.spawn_left + 1])


## Fast March: enemy speed +10%, on every spawn.
func _check_speed(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_SPEED)
	var plain: SimState = _run_at(reg, 0)
	var fast: SimState.EnemyState = Waves.spawn_enemy(st, &"warrior")
	var slow: SimState.EnemyState = Waves.spawn_enemy(plain, &"warrior")
	_expect(near(fast.speed, slow.speed * 1.1), "speed +10%% walks at %s, expected %s" % [fast.speed, slow.speed * 1.1])


## Brittle Wall: the castle's ceiling -20%, applied once at create.
func _check_castle(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_CASTLE)
	var want: float = st.bal.base_hp * 0.8
	_expect(near(st.base_max, want), "castle ceiling is %s, expected %s" % [st.base_max, want])
	_expect(near(st.base_hp, want), "castle opens at %s, expected %s" % [st.base_hp, want])


## Tax Collector: a plot costs 15% more, and the cost floor is still measured against the
## undiscounted price.
func _check_cost(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_COST)
	_expect(near(Pads.cost_of(st, 100.0), 115.0), "a 100 plot costs %s, expected 115" % Pads.cost_of(st, 100.0))
	_expect(near(Pads.cost_of(st, 100.0, true), 115.0), "a 100 upgrade costs %s, expected 115" % Pads.cost_of(st, 100.0, true))
	var floor_price: float = Pads.cost_of(st, 10.0)
	_expect(near(floor_price, 11.5), "a 10 plot costs %s, expected 11.5" % floor_price)


## Veteran Mages: one kind's share doubles and its heal goes to 25%.
func _check_mage(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_MAGE)
	var plain: SimState = _run_at(reg, 0)
	var a: SimRng = SimRng.new(4242)
	var b: SimRng = SimRng.new(4242)
	var veteran: int = 0
	var novice: int = 0
	for i in range(2000):
		if BalanceMath.pick_enemy_kind(st, a, 8) == &"mage":
			veteran += 1
		if BalanceMath.pick_enemy_kind(plain, b, 8) == &"mage":
			novice += 1
	_expect(veteran > novice, "the veteran tier rolls %d mages in 2000, the plain tier %d" % [veteran, novice])
	_expect(veteran > int(float(novice) * 1.5), "the veteran tier rolls %d mages, fewer than 1.5x the plain tier's %d" % [veteran, novice])
	# the heal: 25% of maximum health instead of the balance's 18%
	var healed: float = _heal_of(st)
	var plain_healed: float = _heal_of(plain)
	_expect(healed > plain_healed, "the veteran mage heals %s, the plain mage %s" % [healed, plain_healed])
	_expect(near(healed, ceil(40.0 * 0.25)), "the veteran mage heals %s of 40, expected %s" % [healed, ceil(40.0 * 0.25)])


## Elite Escorts: one elite body on each wave the modifier names, and nowhere else.
func _check_elite(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_ELITE)
	# wave 3 is an offer wave, so the run has already spent that offer when wave 4 opens
	st.wave = 3
	st.wave_timer = 0.0
	st.offer_index = 1
	st.spawn_left = 0
	Waves.update_waves(st, 0.016)
	_expect(st.wave == 4, "the run reached wave %d, expected 4" % st.wave)
	var elite: SimState.EnemyState = null
	for e in st.enemies:
		if e.elite:
			elite = e
	_expect(elite != null, "wave 4 fielded no elite escort")
	if elite != null:
		_expect(elite.kind == &"minion", "the escort is a %s, expected the kind the tier names" % elite.kind)
		var kind_def := st.enemy_defs.get(&"minion") as EnemyDef
		var plain_hp: float = maxf(1.0, BalanceMath.js_round(
			BalanceMath.hp_for_wave(st.bal, 4, st.difficulty, st.m_t) * kind_def.hp_mult))
		_expect(near(elite.hp, BalanceMath.js_round(plain_hp * 1.5)),
			"the escort has %s health, a plain %s has %s" % [elite.hp, elite.kind, plain_hp])
		_expect(elite.hp > plain_hp, "the escort has %s health, a plain body %s" % [elite.hp, plain_hp])
	# wave 5 is a mini boss wave and not an elite wave
	st.wave = 4
	st.wave_timer = 0.0
	st.spawn_left = 0
	st.enemies.clear()
	Waves.update_waves(st, 0.016)
	var escort: int = 0
	for e in st.enemies:
		if e.elite:
			escort += 1
	_expect(escort == 0, "wave 5 fielded %d escorts, expected none" % escort)


## Meager Offers: a hand of two, and a reroll that costs twice as much.
func _check_offers(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_OFFERS)
	var plain: SimState = _run_at(reg, 0)
	st.deck = Cards.starter_deck(st.card_defs)
	plain.deck = Cards.starter_deck(plain.card_defs)
	Cards.draw(st)
	Cards.draw(plain)
	_expect(st.offer_cards.size() == 2, "the hand holds %d cards, expected 2" % st.offer_cards.size())
	_expect(plain.offer_cards.size() == plain.bal.hand_size, "the plain hand holds %d, expected %d" % [plain.offer_cards.size(), plain.bal.hand_size])
	st.offer_wave = 5
	plain.offer_wave = 5
	st.offer_rerolls = 1
	plain.offer_rerolls = 1
	_expect(near(Cards.reroll_price(st), Cards.reroll_price(plain) * 2.0),
		"the reroll costs %s, expected %s" % [Cards.reroll_price(st), Cards.reroll_price(plain) * 2.0])


## Warlord's Wrath: boss health +50%, on the boss the tier fields.
func _check_boss(reg: DataRegistry) -> void:
	var st: SimState = _run_at(reg, TIER_BOSS)
	var plain: SimState = _run_at(reg, 0)
	st.wave = 20
	plain.wave = 20
	var heavy: SimState.EnemyState = Waves.spawn_boss(st, true)
	var light: SimState.EnemyState = Waves.spawn_boss(plain, true)
	_expect(near(heavy.hp, light.hp * 1.5), "the boss has %s health, expected %s" % [heavy.hp, light.hp * 1.5])


## Brittle Wall: the heal after a cleared wave is halved. The record is set on a tier 0 run, so
## the one consumer is measured against the same run with the field left neutral.
func _check_clear_heal(reg: DataRegistry) -> void:
	var healed: Array[float] = []
	for scale in [1.0, 0.5]:
		var st: SimState = _run_at(reg, 0)
		st.threat.clear_heal = scale
		st.base_hp = st.base_max * 0.5
		st.wave = 1
		st.spawn_left = 0
		st.enemies.clear()
		st.wave_timer = 1000.0
		var before: float = st.base_hp
		Waves.update_waves(st, 0.0)
		healed.append(st.base_hp - before)
	_expect(healed[0] > 0.0, "a cleared wave healed nothing at the neutral field")
	_expect(absf(healed[1] - BalanceMath.js_round(healed[0] * 0.5)) <= 1.0,
		"the halved heal is %s, expected about half of %s" % [healed[1], healed[0]])


## Warlord's Wrath: the castle takes 10% more from every hit.
func _check_castle_damage(reg: DataRegistry) -> void:
	var taken: Array[float] = []
	for scale in [1.0, 1.1]:
		var st: SimState = _run_at(reg, 0)
		st.threat.castle_damage = scale
		var e: SimState.EnemyState = Waves.spawn_enemy(st)
		e.x = st.bal.base_x
		e.y = st.bal.base_y
		e.atk = 0.0
		Enemies.update_enemies(st, 0.016)
		taken.append(st.stats.base_damage)
	_expect(taken[0] > 0.0, "an enemy at the castle dealt no damage at the neutral field")
	_expect(near(taken[1], taken[0] * 1.1), "the castle took %s, expected %s" % [taken[1], taken[0] * 1.1])


## The validator refuses a modifier its consumer cannot use, so a bad tier fails at boot.
func _check_bad_tier() -> void:
	if not _write_data(BAD_ROOT, true):
		return
	var reg := DataRegistry.load_all(BAD_ROOT)
	var found: bool = false
	for p in DataValidator.validate(reg)["problems"]:
		if p.contains("V22") and p.contains("loot"):
			found = true
	_expect(found, "a tier with loot 0 passed validation")


# --- plumbing -------------------------------------------------------------------------

## The heal a mage of the run does, measured on one damaged neighbour. The mage is placed at
## the origin and its patient a tile away, so the radius the balance states covers it.
func _heal_of(st: SimState) -> float:
	st.enemies.clear()
	var mage: SimState.EnemyState = Waves.spawn_enemy(st, &"mage")
	mage.x = 0.0
	mage.y = 0.0
	var patient: SimState.EnemyState = Waves.spawn_enemy(st, &"warrior")
	patient.x = 1.0
	patient.y = 0.0
	patient.max_hp = 40.0
	patient.hp = 10.0
	mage.cast = 0.0
	Enemies.shaman_cast(st, mage, 0.016)
	return patient.hp - 10.0


func _run_at(reg: DataRegistry, tier: int) -> SimState:
	return Sim.create(2026, tier, [], null, &"normal", RUN_ID, reg)


func near(a: float, b: float) -> bool:
	return absf(a - b) <= 0.0001


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		return
	failures += 1
	print("test_threat_mods: FAIL %s" % message)


## A copy of `res://data` at `root`, with one threat tier per modifier kind and a boss for each
## of them (V10 wants exactly one boss per tier). `bad` writes the loot tier with a value the
## consumer cannot use, for the validation check.
func _write_data(root: String, bad: bool) -> bool:
	_clear_dir(root)
	var dir := DirAccess.open("res://data")
	if dir == null:
		_expect(false, "res://data could not be opened")
		return false
	for d in dir.get_directories():
		if String(d) == "theme":
			continue
		DirAccess.make_dir_recursive_absolute("%s/%s" % [root, d])
		for f in DirAccess.get_files_at("res://data/%s" % d):
			var name := String(f)
			if not (name.ends_with(".tres") or name.ends_with(".csv")):
				continue
			# The tier files and bosses are written below, one per kind, so only tier 0 is copied:
			# whatever tiers the shipped data has or gains cannot collide with these (V10, V18).
			if (String(d) == "threats" or String(d) == "bosses") and not _is_tier_zero("res://data/%s/%s" % [d, name]):
				continue
			if DirAccess.copy_absolute("res://data/%s/%s" % [d, name], "%s/%s/%s" % [root, d, name]) != OK:
				_expect(false, "could not copy data/%s/%s" % [d, name])
				return false
	for f in DirAccess.get_files_at("res://data"):
		var name := String(f)
		if name.ends_with(".tres"):
			if DirAccess.copy_absolute("res://data/%s" % name, "%s/%s" % [root, name]) != OK:
				_expect(false, "could not copy data/%s" % name)
				return false
	DirAccess.make_dir_recursive_absolute("%s/threats" % root)
	DirAccess.make_dir_recursive_absolute("%s/bosses" % root)
	var rows: Array = [
		[TIER_LOOT, Modifier.Kind.LOOT, 0.0 if bad else 0.9, 0.0, &"", []],
		[TIER_HP, Modifier.Kind.HP, 1.1, 0.0, &"", []],
		[TIER_COUNT, Modifier.Kind.COUNT, 1.2, 0.0, &"", []],
		[TIER_SPEED, Modifier.Kind.SPEED, 1.1, 0.0, &"", []],
		[TIER_CASTLE, Modifier.Kind.CASTLE, 0.8, 0.0, &"", []],
		[TIER_COST, Modifier.Kind.COST, 1.15, 0.0, &"", []],
		[TIER_MAGE, Modifier.Kind.MAGE, 2.0, 0.25, &"mage", []],
		[TIER_ELITE, Modifier.Kind.ELITE, 1.5, 0.0, &"minion", [4, 8]],
		[TIER_OFFERS, Modifier.Kind.OFFERS, 2.0, 2.0, &"", []],
		[TIER_BOSS, Modifier.Kind.BOSS, 1.5, 0.0, &"", []],
	]
	for row in rows:
		if not _write_tier(root, int(row[0]), row):
			return false
	return _append_strings(root)


## The name rows the temp tiers and their bosses need (V8, V18): every content resource's
## name key is a row in the table, and no two of them share a key.
func _append_strings(root: String) -> bool:
	var csv := FileAccess.open("%s/i18n/strings.csv" % root, FileAccess.READ)
	if csv == null:
		_expect(false, "the copied strings.csv could not be read")
		return false
	var text := csv.get_as_text()
	csv.close()
	for i in range(1, 11):
		text += "threat.t11_tier_%02d.name,Tier %d,Tier %d\n" % [i, i, i]
		text += "boss.t11_%s.name,Boss %d,Jefe %d\n" % [String(BOSS_IDS[i - 1]).to_snake_case(), i, i]
	var out := FileAccess.open("%s/i18n/strings.csv" % root, FileAccess.WRITE)
	if out == null:
		_expect(false, "the copied strings.csv could not be written")
		return false
	out.store_string(text)
	out.close()
	return true


## True for the tier 0 threat and the tier 0 boss, the only two the temp data set keeps.
func _is_tier_zero(path: String) -> bool:
	var res: Resource = load(path)
	if res == null:
		return false
	return int(res.get("tier")) == 0


## A root from an earlier run of this test would leave a second boss on a tier (V10), so the
## copy starts from nothing.
func _clear_dir(root: String) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		return
	for d in dir.get_directories():
		_clear_dir("%s/%s" % [root, d])
		DirAccess.remove_absolute("%s/%s" % [root, d])
	for f in dir.get_files():
		DirAccess.remove_absolute("%s/%s" % [root, f])


func _write_tier(root: String, tier: int, row: Array) -> bool:
	var mod := Modifier.new()
	mod.kind = row[1]
	mod.value = row[2]
	mod.value2 = row[3]
	mod.target = row[4]
	var waves: Array[int] = []
	for w in row[5]:
		waves.append(int(w))
	mod.at_waves = waves
	var threat := ThreatDef.new()
	threat.id = StringName("tier_%02d" % tier)
	threat.name_key = "threat.t11_tier_%02d.name" % tier
	threat.tier = tier
	threat.m_t = 1.0
	var mods: Array[Modifier] = [mod]
	threat.modifiers = mods
	threat.boss = StringName(BOSS_IDS[tier - 1])
	if ResourceSaver.save(threat, "%s/threats/tier_%02d.tres" % [root, tier]) != OK:
		_expect(false, "could not save tier %d" % tier)
		return false
	var boss := BossDef.new()
	boss.id = StringName(BOSS_IDS[tier - 1])
	boss.name_key = "boss.t11_%s.name" % String(boss.id).to_snake_case()
	boss.scene_path = BOSS_SCENE
	boss.tier = tier
	boss.hp_mult = 1.0
	if ResourceSaver.save(boss, "%s/bosses/%s.tres" % [root, String(boss.id).to_snake_case()]) != OK:
		_expect(false, "could not save the boss of tier %d" % tier)
		return false
	return true
