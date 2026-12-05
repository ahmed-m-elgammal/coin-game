class_name CardMods
extends RefCounted
## Everything the deck changes, as numbers the systems read (ARCHITECTURE 5.4).
##
## The neutral value of every field comes from the effect registry (sim/data/effect_fields.gd),
## so a card that names a field from that table changes a run with no code change here: the
## registry says how the value combines, the card supplies the number, this file multiplies
## the stacks and applies the caps. Nothing in sim/ branches on a card id.
##
## This file is also the one place the deck's ceilings live (agents.md 1.5). A cap on a
## field's own value is clamped once, at build; a cap on a product of fields or on a value
## times a run quantity is applied by the reader that owns it, and no system re-checks a cap
## at its own call site. `EffectFields.CAP_OWNERS` names every cap and its one home.
##
## Built once per run, at create, and rebuilt once per card pick. A step only reads `values`,
## so a card never costs a frame.

var values: Dictionary = {}
## Flags a card switched on: a flag field is true here even when its amount is 0.
var flags: Dictionary = {}
## The run's ceilings, copied at build so a reader can apply its own cap without the balance.
var caps: Caps = null


func _init() -> void:
	for field in EffectFields.FIELDS.keys():
		values[field] = EffectFields.neutral(field)


## The stack count of each card in a deck list: one per copy, which is how a run tracks
## holdings (agents.md 1.4: the stored effect values are per stack).
static func counts_of(deck: Array) -> Dictionary:
	var counts: Dictionary = {}
	for id in deck:
		counts[id] = int(counts.get(id, 0)) + 1
	return counts


## Build the mods from a stack count per card, which is what a run holds after a card offer
## (E4). The ids are applied in sorted order, so the float pile does not depend on the order
## the deck or the offers happened to arrive in (agents.md 4).
static func from_counts(counts: Dictionary, levels: Dictionary, cards: Dictionary, bal: Balance) -> CardMods:
	var out := CardMods.new()
	out.caps = bal.caps if bal != null else null
	var ids: Array = counts.keys()
	ids.sort()
	for id in ids:
		var card := cards.get(id) as CardDef
		if card == null:
			continue
		var level: int = int(levels.get(id, 1))
		var stacks: int = int(counts[id])
		for effect in card.effects:
			if effect == null:
				continue
			out._apply(effect, level, stacks, bal)
	out._apply_caps()
	return out


func _apply(effect: CardEffect, level: int, stacks: int, bal: Balance) -> void:
	if not EffectFields.has(effect.field):
		return
	var v: float = _value_at(effect, level, bal) * float(stacks)
	var field := effect.field
	match int(effect.mode):
		CardEffect.Mode.MUL:
			values[field] = float(values.get(field, 1.0)) * (1.0 + v)
		CardEffect.Mode.ADD:
			values[field] = float(values.get(field, 0.0)) + v
		CardEffect.Mode.FLAG:
			flags[field] = true
			values[field] = 1.0
		CardEffect.Mode.FLAG_ADD:
			flags[field] = true
			values[field] = float(values.get(field, 0.0)) + v
		CardEffect.Mode.CUSTOM:
			values[field] = v


## The value of one effect at one level: the two stored numbers, and the documented curve
## between them. Never a third number in code (agents.md 1.4).
static func _value_at(effect: CardEffect, level: int, bal: Balance) -> float:
	var level_max: int = bal.level_max if bal != null else 7
	if level <= 1 or level_max < 2:
		return effect.l1
	if level >= level_max:
		return effect.l7
	var t: float = float(level - 1) / float(level_max - 1)
	return effect.l1 + (effect.l7 - effect.l1) * t


## Every cap the deck can carry, applied once (agents.md 1.5). Two shapes:
##
##   CAP_VALUE    the field's own value is clamped to its ceiling. This is the whole of the
##                loot multiplier, the enemy-count multiplier, the wolf damage ceiling, the
##                cannon-versus-boss ceiling, and the per-field ceiling on a single damage
##                line (cannon_dmg, sword_dmg).
##   CAP_PRODUCT  the three fields of the damage product are scaled together, so a deck that
##                built 1.96 x 1.96 keeps its shape at 3.5 instead of one field absorbing the
##                whole cut.
##
## A cap on a value times a run quantity (last_stand, coin_dmg, archer_rate_per_tower) cannot
## be applied here because the quantity is not known at build; those three are enforced by the
## reader named in the registry, which is the only place their field is read.
func _apply_caps() -> void:
	for field in EffectFields.FIELDS.keys():
		if EffectFields.cap_kind_of(field) != EffectFields.CAP_VALUE:
			continue
		var ceiling: float = EffectFields.cap_of(field, caps)
		if ceiling == INF:
			continue
		var value: float = float(values.get(field, EffectFields.neutral(field)))
		if value > ceiling:
			values[field] = ceiling
	# bloodPact's own ceiling, on top of the damage product: the bible caps what that one card
	# may add to all damage at 2.1, whatever else the deck is carrying.
	if caps != null and caps.blood_pact_cap > 0.0:
		var all_dmg: float = float(values.get(&"all_dmg", EffectFields.neutral(&"all_dmg")))
		if all_dmg > caps.blood_pact_cap:
			values[&"all_dmg"] = caps.blood_pact_cap
	if caps == null or caps.damage_product <= 0.0:
		return
	var product: float = 1.0
	for field in EffectFields.DAMAGE_PRODUCT_FIELDS:
		product *= float(values.get(field, 1.0))
	if product <= caps.damage_product or product <= 0.0:
		return
	var k: float = pow(caps.damage_product / product, 1.0 / float(EffectFields.DAMAGE_PRODUCT_FIELDS.size()))
	for field in EffectFields.DAMAGE_PRODUCT_FIELDS:
		values[field] = float(values.get(field, 1.0)) * k


## The multiplier or amount for one effect field. A field the deck does not touch keeps its
## neutral value, so a system can read any documented field without a null check.
func get_field(field: StringName) -> float:
	if values.has(field):
		return float(values[field])
	return EffectFields.neutral(field)


## True when the deck actually moves this field, flag or amount. Used to skip a whole rule.
func has_field(field: StringName) -> bool:
	if flags.get(field, false):
		return true
	return get_field(field) != EffectFields.neutral(field)


# --- the three readers that own a cap on a product with a run quantity -------------------

## Arrow Cart: a fraction of archer fire rate for each archer tower on the field, capped at
## 0.32 (the card's own L7 with two stacks). The consumer is BalanceMath.tower_stats_into,
## which passes the count; the cap is here because this is the only place the field is read.
func archer_rate_per_tower(towers: int) -> float:
	var per: float = get_field(&"archer_rate_per_tower")
	if per <= 0.0 or towers <= 0:
		return 0.0
	var ceiling: float = EffectFields.cap_of(&"archer_rate_per_tower", caps)
	return minf(per * float(towers), ceiling)


## Coin Blade: a fraction of hero damage for each coin the hero has picked up in the last
## `Balance.coin_charge_seconds`, capped at 0.48. The consumer is Enemies.card_damage, which
## passes the run's live charge count.
func coin_dmg_bonus(charge: float) -> float:
	var per: float = get_field(&"coin_dmg")
	if per <= 0.0 or charge <= 0.0:
		return 0.0
	var ceiling: float = EffectFields.cap_of(&"coin_dmg", caps)
	return minf(per * charge, ceiling)


## Last Stand: a fraction of tower damage for every percent of the castle's health that is
## missing, capped at `Caps.last_stand_cap`. `missing` is the fraction of health gone, 0 to 1.
func last_stand_bonus(missing: float) -> float:
	var per: float = get_field(&"last_stand")
	if per <= 0.0 or missing <= 0.0:
		return 0.0
	var ceiling: float = EffectFields.cap_of(&"last_stand", caps)
	return minf(per * missing * 100.0, ceiling)


# --- the plain readers, for the systems that read one number -----------------------------

## The loot multiplier, already under its cap. The one reader is Waves._dress.
func loot() -> float:
	return get_field(&"loot")


## The wave-count multiplier, already under its cap. The one reader is Waves.count_mult.
func enemy_count() -> float:
	return get_field(&"enemy_count")
