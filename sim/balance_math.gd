class_name BalanceMath
extends RefCounted
## Every curve and derived number, as pure functions over the balance resource and the run's
## frozen content (ARCHITECTURE 7.1).
##
## This is the file the port plan calls balance_math: the wave curve, the loot curve, enemy
## stats, tower stats, helper levels, prices. No state, no RNG except where a function is
## handed the run's generator on purpose (the speed jitter), and no literal that a player can
## feel: every number comes from `bal` or from a Def the run holds (agents.md 1.1).
##
## Content is looked up through the run (`st.enemy_defs`, `st.tower_defs`), never through a
## file: the registry is frozen at boot, so two runs of one seed read the same numbers.


## JS Math.round: halves go up, not away from zero. The prototype is the reference, so the
## port rounds the way it did, including for negative values.
static func js_round(v: float) -> float:
	return floor(v + 0.5)


## Health of one wave's warrior, before the enemy kind's multiplier. `m_t` is the threat
## tier's health-equivalent multiplier (ARCHITECTURE 5.10), 1.0 at tier 0.
static func wave_hp(bal: Balance, wave: int, difficulty: StringName, m_t: float = 1.0) -> float:
	var d: Difficulty = difficulty_row(bal, difficulty)
	var w: int = maxi(1, wave)
	return bal.hp_base \
		* pow(d.grow, float(mini(w, bal.hp_growth_break_1) - 1)) \
		* pow(d.mid, float(maxi(0, mini(w, bal.hp_growth_break_2) - bal.hp_growth_break_1))) \
		* pow(d.late, float(maxi(0, w - bal.hp_growth_break_2))) \
		* m_t


## The fixed curve loot comes from. It does not follow the health curve on purpose: more
## health means harder, not richer.
static func loot_hp(bal: Balance, wave: int) -> float:
	var w: int = maxi(1, wave)
	return bal.loot_hp_base \
		* pow(bal.loot_growth, float(mini(w, bal.loot_flat_after) - 1)) \
		* pow(bal.loot_flat_growth, float(maxi(0, w - bal.loot_flat_after)))


## The integer health a normal enemy of this wave starts with.
static func hp_for_wave(bal: Balance, wave: int, difficulty: StringName, m_t: float = 1.0) -> float:
	return ceil(wave_hp(bal, wave, difficulty, m_t))


## The coins a normal enemy of this wave is worth. Split out of enemy_stats so a wave log
## can record it without advancing the gameplay generator (ARCHITECTURE 7.3).
static func value_for_wave(bal: Balance, wave: int, difficulty: StringName) -> float:
	var d: Difficulty = difficulty_row(bal, difficulty)
	var raw: float = pow(loot_hp(bal, wave), bal.loot_exponent) * d.loot
	return float(maxi(bal.min_value, int(js_round(raw))))


## How many normal enemies a wave spawns.
static func wave_count(bal: Balance, wave: int, difficulty: StringName) -> int:
	var d: Difficulty = difficulty_row(bal, difficulty)
	# an opening wave that states its own count uses it, so the first two waves can be gentler
	# than the curve without every wave after them moving with it
	var w: int = maxi(1, wave)
	if w <= bal.opening_counts.size() and bal.opening_counts[w - 1] > 0:
		return int(js_round(float(bal.opening_counts[w - 1]) * d.count))
	var base: float = bal.count_base + bal.count_per_wave * float(wave)
	return int(js_round(base * d.count))


## One enemy's stats for a spawn, written straight into the record it belongs to. Takes the
## run because of the speed jitter, which is random site 4 in ARCHITECTURE 7.3, and because
## the kind's multipliers are content. Writing into the record rather than returning a
## dictionary is what keeps a spawn allocation free.
##
## A boss's health is the wave's warrior times the boss multiplier: `mini_boss_hp_mult` on a
## mini boss wave, and `boss_hp_mult` times the boss's own `hp_mult` on the boss wave
## (ARCHITECTURE 5.1, 5.7). The tier's boss therefore carries its own weight, and a mini boss
## is the same creature without the mechanic.
static func enemy_stats_into(st: SimState, e: SimState.EnemyState, wave: int, boss: bool, kind: StringName, final_boss: bool = false) -> void:
	var bal: Balance = st.bal
	var w: int = maxi(1, wave)
	# the tier's own numbers land first: Thick Hides raises every spawn's health, Lean Pockets
	# cuts what a kill is worth, Fast March speeds everything up and Warlord's Wrath makes its
	# boss heavier. ThreatMods is the one record they live on, and 1.0 is neutral.
	var base_hp: float = hp_for_wave(bal, w, st.difficulty, st.m_t) * st.threat.hp
	var hp: float = base_hp
	if boss:
		hp *= bal.boss_hp_mult * boss_def_mult(st) if final_boss else bal.mini_boss_hp_mult
		hp *= st.threat.boss_hp
	var base_value: float = value_for_wave(bal, w, st.difficulty) * st.threat.loot
	var def: EnemyDef = enemy_def(st, default_enemy_kind(st) if boss else kind)
	e.hp = maxf(1.0, js_round(hp * def.hp_mult))
	e.max_hp = e.hp
	var speed_base: float = bal.enemy_speed_base + minf(bal.enemy_speed_wave_cap, float(w) * bal.enemy_speed_per_wave)
	var jitter: float = bal.boss_speed_mult if boss else bal.enemy_speed_jitter_base + st.rng.next_float() * bal.enemy_speed_jitter
	e.speed = speed_base * jitter * def.speed_mult * st.threat.speed
	if boss:
		e.value = maxf(1.0, js_round(base_value * bal.boss_value_mult))
		e.dmg = bal.boss_damage
		e.atk_rate = bal.boss_atk_rate
		e.r = bal.boss_radius
	else:
		e.value = maxf(1.0, js_round(base_value * def.value_mult))
		e.dmg = def.damage
		e.atk_rate = bal.enemy_atk_rate
		e.r = def.radius


## The kind roll for a normal spawn: random site 2 in ARCHITECTURE 7.3.
## The kinds carry their own roll rank and share curve, so a new kind is a data file. A kind
## from a threat tier above the run's is not on the field: the tier's enemies arrive when the
## tier does (ARCHITECTURE 5.10, ThreatDef.new_enemy).
static func pick_enemy_kind(st: SimState, rng: SimRng, wave: int) -> StringName:
	var roll: float = rng.next_float()
	for def in enemy_defs_by_rank(st):
		if def.tier > st.threat_tier:
			continue
		if wave < def.from_wave:
			continue
		var share: float = minf(def.share_max, def.share_start + def.share_growth * float(wave - def.from_wave))
		# Veteran Mages doubles one kind's share, and the kind is named by the modifier's own
		# target, so this stays a field read and never a branch on an id
		if st.threat.mage_target != &"" and def.id == st.threat.mage_target:
			share = minf(1.0, share * st.threat.mage_share)
		if roll < share:
			return def.id
		roll -= share
	return default_enemy_kind(st)


## Effective stats of a tower: its level ladder from the balance, the run's forge multiplier
## and the deck, written into the building record so a step allocates nothing.
static func tower_stats_into(st: SimState, b: SimState.BuildingState, tower_mult: float) -> void:
	var bal: Balance = st.bal
	var def: TowerDef = tower_def(st, b.type)
	var lv: int = b.level - 1
	b.s_dmg = def.damage * pow(bal.tower_dmg_mult, float(lv)) * tower_mult
	# the range the deck adds: the all-tower field, then this tower's own line (hawkEye and
	# archerRange are two different cards, and a tower with no line only takes the first)
	var range_mult: float = st.mods.get_field(&"tower_range")
	if def.range_mod != &"":
		range_mult *= st.mods.get_field(def.range_mod)
	b.s_range = (def.range + bal.tower_range_add * float(lv)) * range_mult
	# the rate the deck adds: this tower's own rate field, then the per-tower field scaled by
	# how many towers of its line stand on the field (Arrow Cart), capped in CardMods
	var rate_mult: float = st.mods.get_field(def.rate_mod)
	if def.per_tower_mod != &"":
		rate_mult *= 1.0 + st.mods.archer_rate_per_tower(line_count(st, def))
	b.s_interval = def.cooldown * pow(bal.tower_cd_mult, float(lv)) / rate_mult
	b.s_splash = def.splash * st.mods.get_field(def.splash_mod)
	if def.splash > 0.0:
		b.s_splash += st.mods.get_field(&"cannon_splash_flat")
	b.s_speed = def.projectile_speed
	b.s_muzzle = float(def.muzzle_count)
	b.s_arc = def.arc
	b.s_hits_flyers = def.hits_flyers
	b.s_reveal = def.reveal_burrow
	b.s_damage_mod = def.damage_mod
	b.s_boss_mod = def.boss_mod
	b.s_arrow_rain = def.arrow_rain
	b.s_sfx = def.sfx
	b.stats_dirty = false


## How many towers of this one's line stand on the field: the count Arrow Cart's per-tower
## rate scales with. A tower that names no line of its own counts as one.
static func line_count(st: SimState, def: TowerDef) -> int:
	if def == null or def.range_mod == &"":
		return 1
	var n: int = 0
	for b in st.buildings:
		var other := tower_def(st, b.type)
		if other != null and other.range_mod == def.range_mod:
			n += 1
	return maxi(n, 1)


## Which level an expensive tower starts at (port plan: middle ring 2, outer ring 3).
static func tower_start_level(bal: Balance, cost: float) -> int:
	if cost >= bal.tower_start_level_high_cost:
		return 3
	if cost >= bal.tower_start_level_mid_cost:
		return 2
	return 1


## Price of the next upgrade of a tower that cost `base_cost`, `step` upgrades in.
static func tower_upgrade_cost(bal: Balance, base_cost: float, step: int) -> float:
	return ceil(maxf(bal.tower_upgrade_cost_min, base_cost * bal.tower_upgrade_cost_base) * pow(bal.tower_upgrade_cost_growth, float(step)))


## Price of the next reroll of the current hand.
static func reroll_cost(bal: Balance, wave: int, rerolls: int) -> float:
	return js_round(float(bal.reroll_base + wave) * pow(bal.reroll_mult, float(rerolls)))


# --- helper levels -------------------------------------------------------------------

static func helper_count(bal: Balance, kind: StringName, level: int) -> int:
	if kind == &"dog":
		return mini(level, bal.dog_count_max)
	return mini(level, bal.peon_count_max)


static func helper_speed(bal: Balance, kind: StringName, level: int) -> float:
	if kind == &"dog":
		return bal.dog_speed_base + float(level - 1) * bal.dog_speed_step
	return bal.peon_speed_base + float(level - 1) * bal.peon_speed_step


static func helper_capacity(bal: Balance, kind: StringName, level: int) -> float:
	if kind == &"dog":
		return bal.dog_capacity_base + float(level - 1) * bal.dog_capacity_step
	return js_round(bal.peon_capacity_level * float(level) * (1.0 + bal.peon_capacity_quad * float(level - 1)))


static func helper_dmg(bal: Balance, kind: StringName, level: int) -> float:
	return bal.dog_dmg_base * pow(bal.dog_dmg_step, float(level - 1))


static func helper_table_rate(bal: Balance, level: int) -> float:
	return bal.peon_table_rate_base + float(level - 1) * bal.peon_table_rate_step


# --- table lookups -------------------------------------------------------------------

static func difficulty_row(bal: Balance, difficulty: StringName) -> Difficulty:
	for row in bal.difficulties:
		if row.id == difficulty:
			return row
	return bal.difficulties[0]


static func enemy_def(st: SimState, kind: StringName) -> EnemyDef:
	var def := st.enemy_defs.get(kind) as EnemyDef
	if def != null:
		return def
	return default_enemy_def(st)


## Enemy kinds that take part in the kind roll, in their declared order. Ties break on the id
## so the order never depends on how a dictionary happened to iterate.
static func enemy_defs_by_rank(st: SimState) -> Array:
	var rows: Array = []
	for def in st.enemy_defs.values():
		if def.roll_rank > 0:
			rows.append(def)
	rows.sort_custom(func(a, b):
		if a.roll_rank != b.roll_rank:
			return a.roll_rank < b.roll_rank
		return String(a.id) < String(b.id))
	return rows


## The kind every roll falls through to: the one that does not take part in the roll.
static func default_enemy_def(st: SimState) -> EnemyDef:
	var best: EnemyDef = null
	for def in st.enemy_defs.values():
		if def.roll_rank != 0:
			continue
		if best == null or String(def.id) < String(best.id):
			best = def
	return best


static func default_enemy_kind(st: SimState) -> StringName:
	var def := default_enemy_def(st)
	return def.id if def != null else &""


## The tier boss's own health multiplier on top of `Balance.boss_hp_mult` (ARCHITECTURE
## 5.7). A standard boss states 1.0; a tier that fields a tougher one states its multiplier.
## A run with no boss def, which V7 rules out, gets the standard boss instead of a crash.
static func boss_def_mult(st: SimState) -> float:
	if st.boss_def == null or st.boss_def.hp_mult <= 0.0:
		return 1.0
	return st.boss_def.hp_mult


static func tower_def(st: SimState, type: StringName) -> TowerDef:
	var def := st.tower_defs.get(type) as TowerDef
	if def != null:
		return def
	var best: TowerDef = null
	for t in st.tower_defs.values():
		if best == null or String(t.id) < String(best.id):
			best = t
	return best


## The solids one scenery model occupies, from the clearing's typed table.
static func prop_parts(bal: Balance, model: StringName) -> Array[PropPart]:
	for row in bal.prop_solids:
		if row.model == model:
			return row.parts
	var none: Array[PropPart] = []
	return none
