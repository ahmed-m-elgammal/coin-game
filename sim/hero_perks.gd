class_name HeroPerks
extends RefCounted
## What a hero does at level 1, 4 and 7, one function per mechanic (T9.2).
##
## The data says which mechanic a hero has and what its numbers are (`HeroDef.signature`,
## `.passive`, `.active`); this file is the only place those numbers are read. A run with no
## hero, or a hero whose perk kind is not the one asked for, gets the neutral answer: the
## balance's own value, a 1.0 multiplier, or nothing at all. Nothing here branches on a hero id.


## The hero's level 1 mechanic, or null.
static func signature(st: SimState) -> HeroPerk:
	if st == null or st.hero == null:
		return null
	return st.hero.signature


## The hero's level 4 perk, once the hero is level 4 or higher, or null.
static func passive(st: SimState) -> HeroPerk:
	if st == null or st.hero == null or st.hero.passive == null:
		return null
	if st.hero_level < st.bal.hero_passive_level:
		return null
	return st.hero.passive


## The hero's level 7 rule, once the hero is level 7 or higher, or null. This is the active's
## data for a hero whose level 7 is a button, and the rule itself for a hero whose is not
## (the Tinker's trap, which `HeroDef.active_button` turns off).
static func level7(st: SimState) -> HeroPerk:
	if st == null or st.hero == null or st.hero.active == null:
		return null
	if st.hero_level < st.bal.hero_active_level:
		return null
	return st.hero.active


static func param(perk: HeroPerk, i: int, fallback: float = 0.0) -> float:
	if perk == null or i < 0 or i >= perk.params.size():
		return fallback
	return perk.params[i]


## The perk of this kind at this level, or null: `which` is 1 for the signature, 4 for the
## passive and 7 for the level 7 rule.
static func of_kind(st: SimState, which: int, kind: HeroPerk.Kind) -> HeroPerk:
	var perk: HeroPerk = null
	match which:
		1:
			perk = signature(st)
		4:
			perk = passive(st)
		_:
			perk = level7(st)
	if perk == null or perk.kind != kind:
		return null
	return perk


# --- the Tinker ---------------------------------------------------------------------------

## How long a plot must be stood on before payment starts. The Tinker builds faster, and its
## level 4 passive makes it faster still.
static func pad_delay(st: SimState) -> float:
	var base: float = st.bal.player_pad_delay
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return base
	var share: float = param(sig, 0)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.REPAIR_PULSE)
	if l4 != null:
		share = maxf(share, param(l4, 0, share))
	return base * (1.0 - clampf(share, 0.0, 0.9))


## How fast a plot takes the coins it is handed. The Tinker pays faster than the balance rate.
static func pad_rate_mult(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return 1.0
	return maxf(1.0, param(sig, 1, 1.0))


## What a plot costs, as a multiplier on the listed price. The Tinker's ring is cheaper.
static func pad_cost_mult(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return 1.0
	return clampf(1.0 - param(sig, 2), 0.1, 1.0)


## The share of its maximum health the repair pulse gives back, 0 when the hero has no pulse.
static func repair_share(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return 0.0
	var share: float = param(sig, 4)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.REPAIR_PULSE)
	if l4 != null:
		share = maxf(share, param(l4, 1, share))
	return share


## The Tinker's repair pulse: every interval seconds the castle gets back a share of its
## maximum health. The bible asks for the nearest damaged tower; a tower has no health in this
## build yet (sappers are T12), and the castle is the only thing in a run that takes damage, so
## the pulse repairs the castle until a tower can be damaged. A run with nothing damaged does
## nothing and does not restart the clock.
static func repair_tick(st: SimState, dt: float) -> void:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return
	var interval: float = param(sig, 3)
	if interval <= 0.0:
		return
	st.hero_timer += dt
	if st.hero_timer < interval:
		return
	var share: float = repair_share(st)
	if share <= 0.0 or st.base_max <= 0.0 or st.base_hp >= st.base_max:
		return
	st.hero_timer = 0.0
	st.base_hp = minf(st.base_max, st.base_hp + st.base_max * share)
