class_name Loadout
extends RefCounted
## What a player may bring into a run (docs/META.md 4 and 7): which content is unlocked, whether
## a deck is legal, and the one rule for each. Pure functions over the registry and plain
## numbers, so the deck builder, `Services` and the tests ask the same questions.
##
## Clearing tier `t` opens everything with `unlock_tier <= t + 1` (content bible 1.6); the
## starting set is `unlock_tier == -1`, and tier 0 content is open from the first run.

const REASON_SIZE := "loadout.deck.size"
const REASON_LOCKED := "loadout.deck.locked"
const REASON_DUPLICATE := "loadout.deck.duplicate"
const REASON_UNKNOWN := "loadout.deck.unknown"
const REASON_HERO_LOCKED := "loadout.hero.locked"
const REASON_HERO_UNKNOWN := "loadout.hero.unknown"


static func is_unlocked(unlock_tier: int, cleared_tier: int) -> bool:
	return unlock_tier <= cleared_tier + 1


## The tier whose clear opens content with this `unlock_tier`, or -1 when it is open already.
## The deck builder shows it as the reason on a locked row.
static func tier_to_clear(unlock_tier: int) -> int:
	return maxi(-1, unlock_tier - 1) if unlock_tier > 0 else -1


## Every card and hero the player has, sorted so a draw over it is stable.
static func owned_ids(reg: DataRegistry, cleared_tier: int) -> Array:
	var ids: Array = []
	if reg == null:
		return ids
	for table in [reg.cards, reg.heroes]:
		for key in table:
			var def: Variant = table[key]
			if def != null and is_unlocked(def.unlock_tier, cleared_tier):
				ids.append(StringName(key))
	ids.sort()
	return ids


## Why `deck` is not a legal deck, as translation keys with the id they are about. An empty
## result means it is legal. A deck is exactly `Balance.deck_size` cards, each known, each
## unlocked, none twice.
static func check_deck(deck: Array, reg: DataRegistry, cleared_tier: int) -> Array[Dictionary]:
	var reasons: Array[Dictionary] = []
	var size: int = reg.balance.deck_size
	if deck.size() != size:
		reasons.append({"key": REASON_SIZE, "n": size, "id": &""})
	var seen: Dictionary = {}
	for raw in deck:
		var id := StringName(raw)
		if seen.has(id):
			reasons.append({"key": REASON_DUPLICATE, "n": 0, "id": id})
			continue
		seen[id] = true
		var card := reg.cards.get(id) as CardDef
		if card == null:
			reasons.append({"key": REASON_UNKNOWN, "n": 0, "id": id})
		elif not is_unlocked(card.unlock_tier, cleared_tier):
			reasons.append({"key": REASON_LOCKED, "n": tier_to_clear(card.unlock_tier), "id": id})
	return reasons


## Why `hero` cannot be picked, or an empty array when it can.
static func check_hero(hero: StringName, reg: DataRegistry, cleared_tier: int) -> Array[Dictionary]:
	var def := reg.heroes.get(hero) as HeroDef
	if def == null:
		return [{"key": REASON_HERO_UNKNOWN, "n": 0, "id": hero}]
	if not is_unlocked(def.unlock_tier, cleared_tier):
		return [{"key": REASON_HERO_LOCKED, "n": tier_to_clear(def.unlock_tier), "id": hero}]
	return []
