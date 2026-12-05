class_name BalanceMath
extends RefCounted
## Every curve and derived number, as pure functions over the balance resource.
##
## This is the file the port plan calls balance_math: the wave curve, the loot curve, enemy
## stats, tower stats, helper levels, prices. No state, no RNG except where a function is
## handed the run's generator on purpose (the speed jitter), and no literal that a player
## can feel: every number comes from `bal` (agents.md 1.1).


## JS Math.round: halves go up, not away from zero. The prototype is the reference, so the
## port rounds the way it did, including for negative values.
static func js_round(v: float) -> float:
	return floor(v + 0.5)


## Health of one wave's warrior, before the enemy kind's multiplier.
static func wave_hp(bal: Balance, wave: int, difficulty: StringName) -> float:
	var d: Dictionary = difficulty_row(bal, difficulty)
	var w: int = maxi(1, wave)
	return bal.hp_base \
		* pow(float(d["grow"]), float(mini(w, bal.hp_growth_break_1) - 1)) \
		* pow(float(d["mid"]), float(maxi(0, mini(w, bal.hp_growth_break_2) - bal.hp_growth_break_1))) \
		* pow(float(d["late"]), float(maxi(0, w - bal.hp_growth_break_2)))


## The fixed curve loot comes from. It does not follow the health curve on purpose: more
## health means harder, not richer.
static func loot_hp(bal: Balance, wave: int) -> float:
	var w: int = maxi(1, wave)
	return bal.loot_hp_base \
		* pow(bal.loot_growth, float(mini(w, bal.loot_flat_after) - 1)) \
		* pow(bal.loot_flat_growth, float(maxi(0, w - bal.loot_flat_after)))


## The integer health a normal enemy of this wave starts with.
static func hp_for_wave(bal: Balance, wave: int, difficulty: StringName) -> float:
	return ceil(wave_hp(bal, wave, difficulty))


## The coins a normal enemy of this wave is worth. Split out of enemy_stats so a wave log
## can record it without advancing the gameplay generator (ARCHITECTURE 7.3).
static func value_for_wave(bal: Balance, wave: int, difficulty: StringName) -> float:
	var d: Dictionary = difficulty_row(bal, difficulty)
	var raw: float = pow(loot_hp(bal, wave), bal.loot_exponent) * float(d["loot"])
	return float(maxi(bal.min_value, int(js_round(raw))))


## How many normal enemies a wave spawns.
static func wave_count(bal: Balance, wave: int, difficulty: StringName) -> int:
	var d: Dictionary = difficulty_row(bal, difficulty)
	var base: float = bal.wave_count_base + bal.wave_count_per_wave * float(wave)
	return int(js_round(base * float(d["count"])))


## One enemy's stats for a spawn, written straight into the record it belongs to. Takes the
## generator because of the speed jitter, which is random site 4 in ARCHITECTURE 7.3.
## Writing into the record rather than returning a dictionary is what keeps a spawn
## allocation free.
static func enemy_stats_into(bal: Balance, rng: SimRng, e: SimState.EnemyState, wave: int, boss: bool, kind: StringName, difficulty: StringName) -> void:
	var w: int = maxi(1, wave)
	var base_hp: float = hp_for_wave(bal, w, difficulty)
	var hp: float = base_hp * (bal.boss_hp_mult if boss else 1.0)
	var base_value: float = value_for_wave(bal, w, difficulty)
	var row: Dictionary = enemy_row(bal, default_enemy_kind(bal) if boss else kind)
	e.hp = maxf(1.0, js_round(hp * float(row["hp"])))
	e.max_hp = e.hp
	var speed_base: float = bal.enemy_speed_base + minf(bal.enemy_speed_wave_cap, float(w) * bal.enemy_speed_per_wave)
	var jitter: float = bal.boss_speed_mult if boss else bal.enemy_speed_jitter_base + rng.next_float() * bal.enemy_speed_jitter
	e.speed = speed_base * jitter * float(row["speed"])
	if boss:
		e.value = maxf(1.0, js_round(base_value * bal.boss_value_mult))
		e.dmg = bal.boss_damage
		e.atk_rate = bal.boss_atk_rate
		e.r = bal.boss_radius
	else:
		e.value = maxf(1.0, js_round(base_value * float(row["value"])))
		e.dmg = float(row["dmg"])
		e.atk_rate = bal.enemy_atk_rate
		e.r = float(row["r"])


## The kind roll for a normal spawn: random site 2 in ARCHITECTURE 7.3.
## The rows carry their own roll rank and share curve, so a new kind is a data row.
static func pick_enemy_kind(bal: Balance, rng: SimRng, wave: int) -> StringName:
	var roll: float = rng.next_float()
	for row in enemy_rows_by_rank(bal):
		var from_wave: int = int(row["from_wave"])
		if wave < from_wave:
			continue
		var share: float = minf(float(row["share_max"]), float(row["share"]) + float(row["grow"]) * float(wave - from_wave))
		if roll < share:
			return StringName(row["kind"])
		roll -= share
	return default_enemy_kind(bal)


## Effective stats of a tower: its level ladder from the balance, the run's forge multiplier
## and the deck, written into the building record so a step allocates nothing.
static func tower_stats_into(bal: Balance, b: SimState.BuildingState, mods: CardMods, tower_mult: float) -> void:
	var row: Dictionary = tower_row(bal, b.type)
	var lv: int = b.level - 1
	b.s_dmg = float(row["dmg"]) * pow(bal.tower_dmg_mult, float(lv)) * tower_mult
	b.s_range = (float(row["range"]) + bal.tower_range_add * float(lv)) * mods.get_field(&"tower_range")
	b.s_interval = float(row["cd"]) * pow(bal.tower_cd_mult, float(lv)) / mods.get_field(StringName(row.get("rate_mod", "")))
	b.s_splash = float(row["splash"]) * mods.get_field(StringName(row.get("splash_mod", "")))
	b.s_speed = float(row["speed"])
	b.s_muzzle = float(row["muzzle"])
	b.s_arc = float(row["arc"])
	b.s_hits_flyers = bool(row.get("hits_flyers", true))
	b.s_damage_mod = StringName(row.get("damage_mod", ""))
	b.s_boss_mod = StringName(row.get("boss_mod", ""))
	b.s_arrow_rain = bool(row.get("arrow_rain", false))
	b.s_sfx = StringName(row.get("sfx", ""))
	b.stats_dirty = false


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

static func difficulty_row(bal: Balance, difficulty: StringName) -> Dictionary:
	for row in bal.difficulties:
		if StringName(row["name"]) == difficulty:
			return row
	return bal.difficulties[0]


static func enemy_row(bal: Balance, kind: StringName) -> Dictionary:
	for row in bal.enemy_kinds:
		if StringName(row["kind"]) == kind:
			return row
	return bal.enemy_kinds[0]


## Enemy rows that take part in the kind roll, in their declared order.
static func enemy_rows_by_rank(bal: Balance) -> Array:
	var rows: Array = []
	for row in bal.enemy_kinds:
		if int(row.get("roll_rank", 0)) > 0:
			rows.append(row)
	rows.sort_custom(func(a, b): return int(a["roll_rank"]) < int(b["roll_rank"]))
	return rows


## The kind every roll falls through to: the row that does not take part in the roll.
static func default_enemy_kind(bal: Balance) -> StringName:
	for row in bal.enemy_kinds:
		if int(row.get("roll_rank", 0)) == 0:
			return StringName(row["kind"])
	return StringName(bal.enemy_kinds[0]["kind"])


static func tower_row(bal: Balance, type: StringName) -> Dictionary:
	for row in bal.tower_stats:
		if StringName(row["type"]) == type:
			return row
	return bal.tower_stats[0]


static func pad_row(bal: Balance, kind: StringName, tower_type: StringName = &"") -> Dictionary:
	for row in bal.pads:
		if StringName(row["kind"]) == kind and (tower_type == &"" or StringName(row.get("tower_type", "")) == tower_type):
			return row
	return {}


static func prop_solid_row(bal: Balance, model: StringName) -> Array:
	for row in bal.prop_solids:
		if StringName(row["model"]) == model:
			return row["parts"]
	return []
