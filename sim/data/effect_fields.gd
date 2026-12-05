class_name EffectFields
extends RefCounted
## The closed list of things a card can do (docs/ARCHITECTURE.md 5.4).
##
## This table is the whole extension surface. A card that names a field from here is data
## only; a card that needs a field that is not here is a schema change (agents.md 2.2). Every
## row says how the value combines (`mode`), what the number means (`unit`), which function
## reads it (`consumer`) and what stops the pile from breaking the game (`cap_field`, a Caps
## field name, or `cap`, a number).
##
## `mode` is a CardEffect.Mode value and V5 checks a card's effect against it. A field that
## is both a flag and an amount declares FLAG_ADD.

const FIELDS := {
	&"archer_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd -> towers.gd", "cap_field": &"damage_product"},
	&"archer_rate": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd -> towers.gd", "cap_field": &"damage_product"},
	&"archer_range": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd"},
	&"tower_range": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd"},
	&"armour_pierce": {"mode": CardEffect.Mode.ADD, "unit": "points", "consumer": "towers.gd -> damage"},
	&"multi_shot": {"mode": CardEffect.Mode.ADD, "unit": "arrows", "consumer": "towers.gd"},
	&"focus_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd target pick"},
	&"archer_slow": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd"},
	&"archer_rate_per_tower": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "towers.gd", "cap": 0.32},
	&"arrow_rain_shots": {"mode": CardEffect.Mode.CUSTOM, "unit": "arrows", "consumer": "towers.gd"},
	&"cannon_splash": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd"},
	&"cannon_splash_flat": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "towers.gd"},
	&"cannon_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd", "cap_field": &"damage_product"},
	&"cannon_rate": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd"},
	&"cannon_boss": {"mode": CardEffect.Mode.CUSTOM, "unit": "multiplier", "consumer": "towers.gd", "cap": 4.5, "neutral": 1.0},
	&"armour_strip": {"mode": CardEffect.Mode.ADD, "unit": "points", "consumer": "enemies.gd"},
	&"cannon_burn": {"mode": CardEffect.Mode.ADD, "unit": "fraction/s", "consumer": "enemies.gd"},
	&"chain_shots": {"mode": CardEffect.Mode.CUSTOM, "unit": "shots", "consumer": "towers.gd"},
	&"sword_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "player_sim.gd", "cap_field": &"damage_product"},
	&"hero_rate": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "player_sim.gd"},
	&"hero_speed": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "player_sim.gd"},
	&"magnet_radius": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "drops.gd"},
	&"execute_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd"},
	&"dash_distance": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "player_sim.gd"},
	&"pierce": {"mode": CardEffect.Mode.ADD, "unit": "targets", "consumer": "towers.gd"},
	&"coin_dmg": {"mode": CardEffect.Mode.ADD, "unit": "fraction/coin", "consumer": "card_mods.gd", "cap": 0.48},
	&"tower_aura": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd"},
	&"castle_max_hp": {"mode": CardEffect.Mode.ADD, "unit": "hp", "consumer": "sim_state.gd"},
	&"castle_heal": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "sim_state.gd"},
	&"castle_armor": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd attack"},
	&"thorns": {"mode": CardEffect.Mode.ADD, "unit": "damage", "consumer": "enemies.gd attack"},
	&"castle_slow": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd"},
	&"clear_heal": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "waves.gd"},
	&"wall_burn": {"mode": CardEffect.Mode.ADD, "unit": "fraction/s", "consumer": "enemies.gd at the wall"},
	&"castle_turret": {"mode": CardEffect.Mode.ADD, "unit": "dps", "consumer": "enemies.gd"},
	&"second_wind": {"mode": CardEffect.Mode.FLAG_ADD, "unit": "fraction", "consumer": "sim_state.gd"},
	&"pad_cost": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "pads.gd", "cap_field": &"cost_floor"},
	&"upgrade_cost": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "pads.gd", "cap_field": &"cost_floor"},
	&"wave_gold": {"mode": CardEffect.Mode.ADD, "unit": "coins", "consumer": "stats.gd wave end"},
	&"tool_cost": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "tools.gd"},
	&"loot": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd kill", "cap_field": &"loot_mult"},
	&"interest": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "stats.gd wave end"},
	&"interest_cap": {"mode": CardEffect.Mode.ADD, "unit": "coins", "consumer": "stats.gd"},
	&"table_share": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "stats.gd wave end"},
	&"per_kill_gold": {"mode": CardEffect.Mode.ADD, "unit": "coins", "consumer": "enemies.gd kill"},
	&"wolf_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "helpers.gd", "cap_field": &"wolf_increment"},
	&"wolf_boss_mult": {"mode": CardEffect.Mode.MUL, "unit": "multiplier", "consumer": "helpers.gd"},
	&"wolf_count": {"mode": CardEffect.Mode.ADD, "unit": "wolves", "consumer": "helpers.gd"},
	&"peon_capacity": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "helpers.gd"},
	&"free_peon": {"mode": CardEffect.Mode.ADD, "unit": "peons", "consumer": "helpers.gd"},
	&"helper_count": {"mode": CardEffect.Mode.ADD, "unit": "each", "consumer": "helpers.gd"},
	&"flyer_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd"},
	&"armour_reduce": {"mode": CardEffect.Mode.ADD, "unit": "points", "consumer": "enemies.gd"},
	&"heal_mult": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd mage"},
	&"undead_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd"},
	&"burrow_reveal": {"mode": CardEffect.Mode.FLAG_ADD, "unit": "fraction", "consumer": "enemies.gd"},
	&"boss_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd"},
	&"all_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "card_mods.gd", "cap_field": &"damage_product"},
	&"enemy_count": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "waves.gd", "cap_field": &"enemy_count_mult"},
	&"berserk": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "card_mods.gd"},
	&"last_stand": {"mode": CardEffect.Mode.ADD, "unit": "fraction per %", "consumer": "card_mods.gd", "cap_field": &"last_stand_cap"},
	&"whirlwind": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "player_sim.gd"},
}


static func has(field: StringName) -> bool:
	return FIELDS.has(field)


static func mode_of(field: StringName) -> int:
	var row: Dictionary = FIELDS.get(field, {})
	return int(row.get("mode", CardEffect.Mode.MUL))


## The value a deck that does not touch this field leaves behind: 1 for a multiplier, 0 for
## an amount or a flag. A CUSTOM field whose consumer multiplies says so with its own
## `neutral` row, because its mode alone cannot say which of the two it is.
static func neutral(field: StringName) -> float:
	var row: Dictionary = FIELDS.get(field, {})
	if row.has("neutral"):
		return float(row["neutral"])
	return 1.0 if mode_of(field) == CardEffect.Mode.MUL else 0.0


## What the number means: fraction, points, tiles, seconds, shots, multiplier, flag.
static func unit_of(field: StringName) -> String:
	var row: Dictionary = FIELDS.get(field, {})
	return String(row.get("unit", ""))


## The numeric cap for a field, or INF when it has none.
static func cap_of(field: StringName, caps: Caps) -> float:
	var row: Dictionary = FIELDS.get(field, {})
	if row.has("cap"):
		return float(row["cap"])
	var cap_field: StringName = row.get("cap_field", &"")
	if cap_field != &"" and caps != null:
		return float(caps.get(cap_field))
	return INF


## Every field name, sorted, for a stable dump and for the docs.
static func names() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in FIELDS.keys():
		out.append(k)
	out.sort()
	return out
