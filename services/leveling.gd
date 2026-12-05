class_name Leveling
extends RefCounted
## What it costs to level a card or a hero, and whether a profile can pay (docs/META.md 3).
## Pure functions over `Balance` and the profile, so the collection screen, `Services` and the
## tests ask the same questions. Every number is `Balance.gold_steps` and the copy columns.
##
## A card pays its own rarity's copy column. A hero pays the rare column (content bible 3.4).

const REASON_UNKNOWN := "leveling.unknown"
const REASON_LOCKED := "leveling.locked"
const REASON_MAX := "leveling.max"
const REASON_GOLD := "leveling.gold"
const REASON_COPIES := "leveling.copies"


## The cost of going from `level` to `level + 1` for this content, or an empty dictionary at the
## top. `{"gold": int, "copies": int}`.
static func cost(bal: Balance, def: Resource, level: int) -> Dictionary:
	if level < 1 or level >= bal.level_max:
		return {}
	var step: int = level - 1
	if step >= bal.gold_steps.size():
		return {}
	var column: Array[int] = bal.copies_rare
	if def is CardDef:
		var rarity: int = int((def as CardDef).rarity)
		column = bal.copies_common if rarity == CardDef.Rarity.COMMON else (bal.copies_epic if rarity == CardDef.Rarity.EPIC else bal.copies_rare)
	if step >= column.size():
		return {}
	return {"gold": bal.gold_steps[step], "copies": column[step]}


## The content for an id: a card or a hero.
static func def_of(reg: DataRegistry, id: StringName) -> Resource:
	if reg.cards.has(id):
		return reg.cards[id]
	if reg.heroes.has(id):
		return reg.heroes[id]
	return null


## Why `id` cannot be levelled now, as reasons with a translation key and a number; empty means
## it can. `n` is how much is missing for the two shortfalls.
static func check(profile: Profile, id: StringName, reg: DataRegistry) -> Array[Dictionary]:
	var def := def_of(reg, id)
	if def == null:
		return [{"key": REASON_UNKNOWN, "n": 0, "id": id}]
	if not Loadout.is_unlocked(def.unlock_tier, profile.cleared_tier):
		return [{"key": REASON_LOCKED, "n": Loadout.tier_to_clear(def.unlock_tier), "id": id}]
	var level: int = profile.level_of(id)
	var price := cost(reg.balance, def, level)
	if price.is_empty():
		return [{"key": REASON_MAX, "n": 0, "id": id}]
	var out: Array[Dictionary] = []
	if profile.gold < int(price["gold"]):
		out.append({"key": REASON_GOLD, "n": int(price["gold"]) - profile.gold, "id": id})
	if profile.copies_of(id) < int(price["copies"]):
		out.append({"key": REASON_COPIES, "n": int(price["copies"]) - profile.copies_of(id), "id": id})
	return out
