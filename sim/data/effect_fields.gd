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
##
## `consumer` is one function, written `file.gd:function`, and it is the only place the field
## is read. That is the T8.1 contract: 60 cards mean 62 fields with one home each, not 60 code
## paths. `tests/test_card_mods.gd` walks this table and fails if a named function is missing
## or if a field stops reaching its consumer.
##
## `cap_kind` says how the cap is applied:
##
##   CAP_VALUE    the field's own value is clamped at build time, in card_mods.gd.
##   CAP_PRODUCT  several fields share one ceiling on their product, applied in
##                card_mods.gd `_apply_caps`.
##   CAP_DERIVED  the value is multiplied by a run quantity (coins, towers, missing health)
##                and the ceiling is on that product, applied by the CardMods reader named as
##                the consumer.
##   CAP_FLOOR    the field scales a price and the cap is a floor on the price, applied in
##                pads.gd `cost_of`.
##
## `cap_increment` marks the one cap that is written as a bonus rather than a multiplier:
## Caps.wolf_increment 0.96 means +96%, so the ceiling on the wolf damage value is 1.96.

const CAP_NONE := 0
const CAP_VALUE := 1
const CAP_PRODUCT := 2
const CAP_DERIVED := 3
const CAP_FLOOR := 4

## The three fields whose product carries the damage ceiling. The registry names the cap on
## each of them so a designer sees it next to the card, and `_apply_caps` scales the three
## together so the ratio a deck built stays the ratio it plays.
const DAMAGE_PRODUCT_FIELDS: Array[StringName] = [&"archer_dmg", &"archer_rate", &"all_dmg"]

const FIELDS := {
	&"archer_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage", "cap_field": &"damage_product", "cap_kind": CAP_PRODUCT},
	&"archer_rate": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "balance_math.gd:tower_stats_into", "cap_field": &"damage_product", "cap_kind": CAP_PRODUCT},
	&"archer_range": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "balance_math.gd:tower_stats_into"},
	&"tower_range": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "balance_math.gd:tower_stats_into"},
	&"armour_pierce": {"mode": CardEffect.Mode.ADD, "unit": "points", "consumer": "enemies.gd:apply_hit"},
	&"multi_shot": {"mode": CardEffect.Mode.ADD, "unit": "arrows", "consumer": "towers.gd:_fire"},
	&"focus_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd:update_buildings"},
	&"archer_slow": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd:apply_hit"},
	&"archer_rate_per_tower": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "card_mods.gd:archer_rate_per_tower", "cap": 0.32, "cap_kind": CAP_DERIVED},
	&"arrow_rain_shots": {"mode": CardEffect.Mode.CUSTOM, "unit": "arrows", "consumer": "towers.gd:update_buildings"},
	&"arrow_rain_every": {"mode": CardEffect.Mode.CUSTOM, "unit": "shots", "consumer": "towers.gd:update_buildings", "floor": 2},
	&"cannon_splash": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "balance_math.gd:tower_stats_into"},
	&"cannon_splash_flat": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "balance_math.gd:tower_stats_into"},
	&"cannon_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage", "cap_field": &"damage_product", "cap_kind": CAP_VALUE},
	&"cannon_rate": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "balance_math.gd:tower_stats_into"},
	&"cannon_boss": {"mode": CardEffect.Mode.CUSTOM, "unit": "multiplier", "consumer": "enemies.gd:card_damage", "cap": 4.5, "neutral": 1.0, "cap_kind": CAP_VALUE},
	&"armour_strip": {"mode": CardEffect.Mode.ADD, "unit": "points", "consumer": "enemies.gd:apply_hit"},
	&"cannon_burn": {"mode": CardEffect.Mode.ADD, "unit": "fraction/s", "consumer": "enemies.gd:apply_hit"},
	&"chain_shots": {"mode": CardEffect.Mode.CUSTOM, "unit": "shots", "consumer": "towers.gd:update_buildings"},
	&"sword_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage", "cap_field": &"damage_product", "cap_kind": CAP_VALUE},
	&"hero_rate": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "player_sim.gd:_attack"},
	&"hero_speed": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "player_sim.gd:update_player"},
	&"magnet_radius": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "player_sim.gd:_magnet"},
	&"execute_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage"},
	&"dash_distance": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "player_sim.gd:update_player"},
	&"pierce": {"mode": CardEffect.Mode.ADD, "unit": "targets", "consumer": "projectiles.gd:update_shots"},
	&"coin_dmg": {"mode": CardEffect.Mode.ADD, "unit": "fraction/coin", "consumer": "card_mods.gd:coin_dmg_bonus", "cap": 0.48, "cap_kind": CAP_DERIVED},
	&"tower_aura": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "towers.gd:update_buildings"},
	&"castle_max_hp": {"mode": CardEffect.Mode.ADD, "unit": "hp", "consumer": "sim.gd:_apply_castle_cards"},
	&"castle_heal": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "sim.gd:_apply_castle_cards"},
	&"castle_armor": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd:update_enemies"},
	&"thorns": {"mode": CardEffect.Mode.ADD, "unit": "damage", "consumer": "enemies.gd:update_enemies"},
	&"castle_slow": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd:update_enemies"},
	&"clear_heal": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "waves.gd:update_waves"},
	&"wall_burn": {"mode": CardEffect.Mode.ADD, "unit": "fraction/s", "consumer": "enemies.gd:update_enemies"},
	&"castle_turret": {"mode": CardEffect.Mode.ADD, "unit": "dps", "consumer": "enemies.gd:update_enemies"},
	&"second_wind": {"mode": CardEffect.Mode.FLAG_ADD, "unit": "fraction", "consumer": "enemies.gd:update_enemies"},
	&"pad_cost": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "pads.gd:cost_of", "cap_field": &"cost_floor", "cap_kind": CAP_FLOOR},
	&"upgrade_cost": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "pads.gd:cost_of", "cap_field": &"cost_floor", "cap_kind": CAP_FLOOR},
	&"wave_gold": {"mode": CardEffect.Mode.ADD, "unit": "coins", "consumer": "waves.gd:wave_end_bonus"},
	&"tool_cost": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "tools.gd:price_of"},
	&"loot": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "waves.gd:_dress", "cap_field": &"loot_mult", "cap_kind": CAP_VALUE},
	&"interest": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "waves.gd:wave_end_bonus"},
	&"interest_cap": {"mode": CardEffect.Mode.ADD, "unit": "coins", "consumer": "waves.gd:wave_end_bonus"},
	&"table_share": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "waves.gd:wave_end_bonus"},
	&"per_kill_gold": {"mode": CardEffect.Mode.ADD, "unit": "coins", "consumer": "enemies.gd:kill_enemy"},
	&"wolf_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage", "cap_field": &"wolf_increment", "cap_kind": CAP_VALUE, "cap_increment": true},
	&"wolf_boss_mult": {"mode": CardEffect.Mode.MUL, "unit": "multiplier", "consumer": "enemies.gd:card_damage"},
	&"wolf_count": {"mode": CardEffect.Mode.ADD, "unit": "wolves", "consumer": "helpers.gd:sync_from_mods"},
	&"peon_capacity": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "helpers.gd:capacity"},
	&"free_peon": {"mode": CardEffect.Mode.ADD, "unit": "peons", "consumer": "helpers.gd:sync_from_mods"},
	&"helper_count": {"mode": CardEffect.Mode.ADD, "unit": "each", "consumer": "helpers.gd:sync_from_mods"},
	&"flyer_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage"},
	&"armour_reduce": {"mode": CardEffect.Mode.ADD, "unit": "points", "consumer": "enemies.gd:apply_hit"},
	&"heal_mult": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:shaman_cast"},
	&"undead_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage"},
	&"burrow_reveal": {"mode": CardEffect.Mode.FLAG_ADD, "unit": "fraction", "consumer": "enemies.gd:update_enemies"},
	&"boss_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage"},
	&"all_dmg": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "enemies.gd:card_damage", "cap_field": &"damage_product", "cap_kind": CAP_PRODUCT},
	&"enemy_count": {"mode": CardEffect.Mode.MUL, "unit": "fraction", "consumer": "waves.gd:count_mult", "cap_field": &"enemy_count_mult", "cap_kind": CAP_VALUE},
	&"berserk": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "enemies.gd:card_damage"},
	&"last_stand": {"mode": CardEffect.Mode.ADD, "unit": "fraction per %", "consumer": "card_mods.gd:last_stand_bonus", "cap_field": &"last_stand_cap", "cap_kind": CAP_DERIVED},
	&"whirlwind": {"mode": CardEffect.Mode.ADD, "unit": "fraction", "consumer": "player_sim.gd:_attack"},
	&"whirlwind_reach": {"mode": CardEffect.Mode.ADD, "unit": "tiles", "consumer": "player_sim.gd:_attack", "cap": 2.0, "cap_kind": CAP_VALUE},
}

## Every cap in `Caps`, and the one function that enforces it. A cap that is not in here is
## not enforced anywhere, which is the failure this table exists to make impossible: the test
## walks `Caps` and fails on a row it cannot find here. The five rows that name a card field
## enforce it in the same function the field names above.
const CAP_OWNERS := {
	&"damage_product": "card_mods.gd:_apply_caps",
	&"loot_mult": "card_mods.gd:_apply_caps",
	&"cost_floor": "pads.gd:cost_of",
	&"tool_spend_share": "tools.gd:within_spend_share",
	&"hero_level_mult": "player_sim.gd:weapon_mult",
	&"wolf_increment": "card_mods.gd:_apply_caps",
	&"last_stand_cap": "card_mods.gd:last_stand_bonus",
	&"enemy_count_mult": "card_mods.gd:_apply_caps",
	&"blood_pact_cap": "card_mods.gd:_apply_caps",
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


## The one function that reads this field, as `file.gd:function`.
## The smallest value a card may state for `field`, or INF when it has no floor. The floor is
## data, next to the field, so the rule lives in one place instead of in the consumer.
static func floor_of(field: StringName) -> float:
	var row: Dictionary = FIELDS.get(field, {})
	return float(row.get("floor", INF))


static func consumer_of(field: StringName) -> String:
	var row: Dictionary = FIELDS.get(field, {})
	return String(row.get("consumer", ""))


## How this field's cap is applied (CAP_VALUE, CAP_PRODUCT, CAP_DERIVED, CAP_FLOOR), or
## CAP_NONE when it has none.
static func cap_kind_of(field: StringName) -> int:
	var row: Dictionary = FIELDS.get(field, {})
	return int(row.get("cap_kind", CAP_NONE))


## The ceiling on this field's value, or INF when it has none. A cap written as a bonus
## (`cap_increment`: Caps.wolf_increment 0.96 is +96%) is turned into the ceiling on the
## multiplier it produces, so every caller compares a value to a value.
static func cap_of(field: StringName, caps: Caps) -> float:
	var row: Dictionary = FIELDS.get(field, {})
	var ceiling: float = INF
	if row.has("cap"):
		ceiling = float(row["cap"])
	else:
		var cap_field: StringName = row.get("cap_field", &"")
		if cap_field != &"" and caps != null:
			ceiling = float(caps.get(cap_field))
	if ceiling == INF:
		return INF
	if bool(row.get("cap_increment", false)) and mode_of(field) == CardEffect.Mode.MUL:
		return 1.0 + ceiling
	return ceiling


## The cap's own name, `cap_field` or the number as text, for the test's report.
static func cap_name_of(field: StringName) -> String:
	var row: Dictionary = FIELDS.get(field, {})
	if row.has("cap_field"):
		return String(row["cap_field"])
	if row.has("cap"):
		return str(row["cap"])
	return ""


## The one function that enforces a Caps field, as `file.gd:function`.
static func cap_owner_of(cap_field: StringName) -> String:
	return String(CAP_OWNERS.get(cap_field, ""))


## Every field name, sorted, for a stable dump and for the docs.
static func names() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in FIELDS.keys():
		out.append(k)
	out.sort()
	return out
