class_name Rewards
extends RefCounted
## What a finished run pays (docs/META.md 2, content bible 5). Pure functions over `Balance`
## and plain numbers: no scene tree, no profile, so the test and the bench read the same rule.
##
## Gold is `round(gold_per_wave * waves * (1 + gold_tier_step * (tier - 1)))`, with the tier term
## floored at tier 1 so tier 0 pays the base, plus the boss and first-clear bonuses, times
## `loss_gold_bonus` when the run before was lost. Copies are `copies_base + copies_per_wave *
## waves + copies_boss if the final boss died`, and always at least `copies_base`.


## Gold for one run. `loss_bonus` is true when the previous run was lost and has not yet been
## paid back.
static func gold(bal: Balance, waves_cleared: int, boss_died: bool, tier: int, first_clear: bool, loss_bonus: bool) -> int:
	var tier_factor: float = 1.0 + bal.gold_tier_step * float(maxi(0, tier - 1))
	var total: float = float(bal.gold_per_wave) * float(maxi(0, waves_cleared)) * tier_factor
	if boss_died:
		total += float(bal.gold_boss)
	if first_clear:
		total += float(bal.gold_first_clear)
	if loss_bonus:
		total *= bal.loss_gold_bonus
	return int(round(total))


## Copies for one run, before they are split between cards.
static func copies(bal: Balance, waves_cleared: int, boss_died: bool) -> int:
	var total: float = float(bal.copies_base) + bal.copies_per_wave * float(maxi(0, waves_cleared))
	if boss_died:
		total += float(bal.copies_boss)
	return maxi(bal.copies_base, int(round(total)))


## Split `total` copies: `deck_copy_share` of them evenly over `deck`, the rest over random
## ids from `owned`. Returns `{id: copies}`. The draws come from a generator seeded with
## `seed_value`, so one run key always pays the same copies. This is a between-run draw: it is
## not one of the six sim draw sites (ARCHITECTURE 7.3) and never touches `state.rng`.
static func split_copies(bal: Balance, total: int, deck: Array, owned: Array, seed_value: int) -> Dictionary:
	var out: Dictionary = {}
	if total <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var deck_ids: Array = deck.duplicate()
	deck_ids.sort()
	var pool: Array = owned.duplicate()
	pool.sort()
	var deck_share: int = int(round(float(total) * bal.deck_copy_share)) if not deck_ids.is_empty() else 0
	var rest: int = total - deck_share
	if pool.is_empty():
		# nothing owned to draw from: the rest goes to the deck rather than vanishing
		deck_share += rest
		rest = 0
		if deck_ids.is_empty():
			return out
	if not deck_ids.is_empty():
		var each: int = deck_share / deck_ids.size()
		var left: int = deck_share % deck_ids.size()
		for id in deck_ids:
			out[id] = int(out.get(id, 0)) + each
		for i in range(left):
			var pick: Variant = deck_ids[rng.randi_range(0, deck_ids.size() - 1)]
			out[pick] = int(out.get(pick, 0)) + 1
	for i in range(rest):
		var pick2: Variant = pool[rng.randi_range(0, pool.size() - 1)]
		out[pick2] = int(out.get(pick2, 0)) + 1
	return out
