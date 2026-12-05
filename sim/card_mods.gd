class_name CardMods
extends RefCounted
## Everything the deck changes, as numbers the systems read (ARCHITECTURE 5.4).
##
## The neutral value of every field comes from the effect registry (sim/data/effect_fields.gd),
## so a card that names a field from that table changes a run with no code change here: the
## registry says how the value combines, the card supplies the number, this file multiplies
## the stacks and applies the caps. Nothing in sim/ branches on a card id.
##
## Built once per run, at create. A step only reads `values`, so a card never costs a frame.

var values: Dictionary = {}
## Flags a card switched on: a flag field is true here even when its amount is 0.
var flags: Dictionary = {}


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
	out._apply_caps(bal)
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


## The two caps this file owns (agents.md 1.5): the damage product and the loot multiplier.
## Both are applied once, here, rather than at any call site.
func _apply_caps(bal: Balance) -> void:
	if bal == null or bal.caps == null:
		return
	var product: float = float(values.get(&"archer_dmg", 1.0)) * float(values.get(&"archer_rate", 1.0)) * float(values.get(&"all_dmg", 1.0))
	if product > bal.caps.damage_product and product > 0.0:
		var k: float = pow(bal.caps.damage_product / product, 1.0 / 3.0)
		values[&"archer_dmg"] = float(values.get(&"archer_dmg", 1.0)) * k
		values[&"archer_rate"] = float(values.get(&"archer_rate", 1.0)) * k
		values[&"all_dmg"] = float(values.get(&"all_dmg", 1.0)) * k
	values[&"loot"] = minf(float(values.get(&"loot", 1.0)), bal.caps.loot_mult)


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
