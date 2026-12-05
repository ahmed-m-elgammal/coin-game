class_name PowerIndex
extends RefCounted
## The loadout power index (content bible 3.14, docs/META.md 3): how much more damage a deck at
## its saved levels does than the same deck at level 1. Enemy health is multiplied by
## `PI ^ Balance.pi_exponent`, so levelling a deck makes the waves harder by most of what it
## adds, and a stronger player is not a free win.
##
## The deck is taken with one stack per card, because a 20-wave run sees about 6 picks (bible
## 3.14), and the hero counts at its own level. At level 1 across the board the two sides are the
## same computation, so PI is exactly 1.0 and every existing run is unchanged.
##
## Not a run draw and not a step: computed once, at `Sim.create`, from data the run already has.


## PI for a deck, its card levels and the hero level.
static func compute(deck: Array, levels: Dictionary, hero_level: int, cards: Dictionary, bal: Balance) -> float:
	var counts: Dictionary = {}
	for id in deck:
		counts[id] = 1
	var at_level: CardMods = CardMods.from_counts(counts, levels, cards, bal)
	var at_one: CardMods = CardMods.from_counts(counts, {}, cards, bal)
	var base: float = _power(at_one, 1, bal)
	if base <= 0.0:
		return 1.0
	return _power(at_level, hero_level, bal) / base


## The weighted damage one loadout does: all-damage times the archer, cannon and hero shares.
static func _power(mods: CardMods, hero_level: int, bal: Balance) -> float:
	var all_dmg: float = float(mods.values.get(&"all_dmg", 1.0))
	var archer: float = float(mods.values.get(&"archer_dmg", 1.0)) * float(mods.values.get(&"archer_rate", 1.0))
	var splash: float = float(mods.values.get(&"cannon_splash", 1.0))
	var cannon: float = 1.0 + bal.pi_splash_share * (splash - 1.0)
	var hero: float = float(mods.values.get(&"sword_dmg", 1.0)) * PlayerSim.level_mult(bal, hero_level)
	return all_dmg * (bal.pi_weight_archer * archer + bal.pi_weight_cannon * cannon + bal.pi_weight_hero * hero)
