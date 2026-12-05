class_name Cards
extends RefCounted
## The card offer: when a hand opens, what is in it, what a reroll costs, and what picking
## one does (ARCHITECTURE 5.1, 7.3; content bible 3.13, 3.14).
##
## Six times a run, after the waves its RunDef names, the run stops and offers a hand out of
## the deck. This file is the whole of that: the bench and the game both come through it, so
## what the autopilot picks and what the player picks are one code path (T4.2).
##
## The hand lives in plain fields on SimState rather than in an object, so the whole run
## serialises (D4) and opening one costs no record on the step path.
##
## Every draw here is random site 6 in ARCHITECTURE 7.3: the weighted pick and the
## "avoid what the run already took" filter.

## The keys of Balance.rarity_weight, indexed by CardDef.Rarity. Names of a data field, not
## values: a card's rarity is what picks its weight out of that dictionary.
const RARITY_KEYS := ["common", "rare", "epic"]


## The deck a run opens with when nobody hands it one: every card the content marks as a
## starting card, which is what `unlock_tier` below zero means on `CardDef`. Sorted by id, so
## the deck never depends on the order the registry scanned its files in. The profile replaces
## this with the player's own deck when T13.1 lands; until then this is what makes an offer
## exist at all.
static func starter_deck(defs: Dictionary) -> Array[StringName]:
	var ids: Array[StringName] = []
	for key in defs:
		var card := defs[key] as CardDef
		if card != null and card.unlock_tier < 0:
			ids.append(StringName(key))
	ids.sort()
	return ids


## True when the run owes an offer after `wave`: the next entry of the run's offer_waves.
static func due(st: SimState, wave: int) -> bool:
	if wave <= 0 or st.offer_index >= st.offer_waves.size():
		return false
	return st.offer_waves[st.offer_index] == wave


## Open the offer that follows the wave just finished. The run's next offer wave is consumed
## whether or not a hand came out, so a data set with no cards cannot fire the same offer
## twice. The run pauses only when there is something to pick.
static func open(st: SimState) -> bool:
	if st.offer_index < st.offer_waves.size():
		st.offer_index += 1
	st.stats.offers += 1
	st.offer_wave = st.wave
	st.offer_rerolls = 0
	draw(st)
	st.offer_active = not st.offer_cards.is_empty()
	st.events.append({
		"type": &"card_offer",
		"wave": st.offer_wave,
		"cards": st.offer_cards.size(),
		"price": reroll_price(st),
	})
	return st.offer_active


## What the next reroll of the open hand costs: `reroll_base + wave`, times `reroll_mult` for
## every reroll already taken on this hand (ARCHITECTURE 5.1, BalanceMath.reroll_cost), times
## the tier's own multiplier (Modifier.OFFERS, the Meager Offers tier).
static func reroll_price(st: SimState) -> float:
	return BalanceMath.js_round(BalanceMath.reroll_cost(st.bal, st.offer_wave, st.offer_rerolls) * st.threat.offer_reroll)


## Pay for and draw a new hand. The price comes out of the run's coins, not the profile's
## gold: a reroll is a decision inside the run (content bible 3.13).
static func reroll(st: SimState) -> bool:
	if not st.offer_active:
		return false
	var price: float = reroll_price(st)
	if st.player.coins < price:
		return false
	st.player.coins -= price
	st.stats.add_spent("reroll", price)
	st.stats.rerolls += 1
	st.offer_rerolls += 1
	draw(st)
	# a hand that came back empty has nothing to pick, so the run does not wait for one
	st.offer_active = not st.offer_cards.is_empty()
	st.events.append({"type": &"card_reroll", "wave": st.offer_wave, "price": price})
	return true


## Take the card at `index`. Its stack goes into the run's counts, the deck's mods are rebuilt
## once, and every building's cached stats are marked stale so the next tower pass recomputes
## them (the card changes what a tower does, and the cache is what keeps a step cheap).
static func pick(st: SimState, index: int) -> bool:
	if not st.offer_active or index < 0 or index >= st.offer_cards.size():
		return false
	var id: StringName = st.offer_cards[index]
	st.card_counts[id] = int(st.card_counts.get(id, 0)) + 1
	st.card_picks[id] = int(st.card_picks.get(id, 0)) + 1
	st.stats.cards_taken += 1
	st.mods = CardMods.from_counts(st.card_counts, st.card_levels, st.card_defs, st.bal)
	for b in st.buildings:
		b.stats_dirty = true
	# a card that brings a wolf or a peon brings it now, not at the next kennel
	Helpers.sync_from_mods(st)
	st.offer_active = false
	st.offer_cards.clear()
	st.events.append({"type": &"card_taken", "card": id, "wave": st.offer_wave})
	return true


## Fill `st.offer_cards` with this hand: `Balance.hand_size` cards out of the deck, one of them
## a card the run has not picked yet, and no card twice. A tier that states its own hand size
## (Modifier.OFFERS, the Meager Offers tier) fills that many instead.
static func draw(st: SimState) -> void:
	st.offer_cards.clear()
	var hand: int = st.threat.offer_hand if st.threat.offer_hand > 0 else st.bal.hand_size
	if hand <= 0:
		return
	var pool: Array[StringName] = _eligible(st)
	if pool.is_empty():
		return
	# breadth before depth: one card the run has not taken yet goes in first (bible 3.13)
	var untaken: Array[StringName] = []
	for id in pool:
		if int(st.card_picks.get(id, 0)) == 0:
			untaken.append(id)
	if not untaken.is_empty():
		st.offer_cards.append(_weighted_pick(st, untaken))
	while st.offer_cards.size() < hand:
		var rest: Array[StringName] = []
		for id in pool:
			if not st.offer_cards.has(id):
				rest.append(id)
		if rest.is_empty():
			break
		st.offer_cards.append(_weighted_pick(st, rest))
	_add_wild(st, hand)


## The run's wild offer: the last slot of that hand is a card the player owns but did not
## bring, so a collection is worth having beyond the eight in the deck. It draws through the
## run's generator only when it applies, so a run with nothing owned outside the deck, or no
## wild offer, plays exactly as before. A reroll keeps the wild slot.
static func _add_wild(st: SimState, hand: int) -> void:
	if st.wild_offer <= 0 or st.offer_index != st.wild_offer or st.offer_cards.is_empty():
		return
	var outside: Array[StringName] = []
	for id in st.owned:
		var key := StringName(id)
		var card := st.card_defs.get(key) as CardDef
		if card == null or st.deck.has(key) or st.offer_cards.has(key) or outside.has(key):
			continue
		if int(st.card_counts.get(key, 0)) >= maxi(1, card.max_stacks):
			continue
		outside.append(key)
	if outside.is_empty():
		return
	outside.sort()
	var pick: StringName = _weighted_pick(st, outside)
	if st.offer_cards.size() >= hand:
		st.offer_cards[st.offer_cards.size() - 1] = pick
	else:
		st.offer_cards.append(pick)


## The deck cards this run can still be offered: they exist in the registry, and the run is
## below the card's stack limit. Sorted by id, so the hand never depends on deck order.
static func _eligible(st: SimState) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in st.deck:
		var key := StringName(id)
		if not ids.has(key):
			ids.append(key)
	ids.sort()
	var out: Array[StringName] = []
	for id in ids:
		var card := st.card_defs.get(id) as CardDef
		if card == null:
			continue
		if int(st.card_counts.get(id, 0)) >= maxi(1, card.max_stacks):
			continue
		out.append(id)
	return out


## One weighted pick out of `list`, through the run's generator. Rarity weight from
## `Balance.rarity_weight`, and a card at the level the hero passive turns on draws heavier
## (`Balance.level4_draw_weight`, ARCHITECTURE 5.1).
static func _weighted_pick(st: SimState, list: Array[StringName]) -> StringName:
	var total: float = 0.0
	for id in list:
		total += _weight(st, id)
	var roll: float = st.rng.next_float() * total
	for id in list:
		roll -= _weight(st, id)
		if roll <= 0.0:
			return id
	return list[list.size() - 1]


static func _weight(st: SimState, id: StringName) -> float:
	var card := st.card_defs.get(id) as CardDef
	var weight: float = 1.0
	if card != null:
		var key: String = RARITY_KEYS[clampi(int(card.rarity), 0, RARITY_KEYS.size() - 1)]
		weight = float(st.bal.rarity_weight.get(key, 1.0))
		if int(st.card_levels.get(id, 1)) >= st.bal.hero_passive_level:
			weight *= st.bal.level4_draw_weight
	return maxf(weight, 0.0)
