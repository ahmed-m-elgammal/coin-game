class_name CardPredicates
extends RefCounted
## The closed list of unlock predicates a card may name in `requires` (V17).
##
## A predicate is a fact about the run that must be true before the card can be offered:
## `needs_cannon` means "do not offer this until a cannon exists". The consumer is the offer
## draw in sim/cards.gd; a predicate with no consumer is a bug, and a card naming a predicate
## that is not here fails V17 rather than being silently never offered.
##
## The list starts with the two ARCHITECTURE section 9 names and grows with the card roster at
## E8, one row per predicate and one branch in cards.gd, in the same commit.

const PREDICATES := [&"needs_cannon", &"needs_wolf"]


static func has(predicate: StringName) -> bool:
	return PREDICATES.has(predicate)


static func names() -> Array[StringName]:
	var out: Array[StringName] = []
	for p in PREDICATES:
		out.append(p)
	return out
