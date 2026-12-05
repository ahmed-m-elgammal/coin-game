class_name ThreatMods
extends RefCounted
## The threat tier's modifiers, resolved once at create from its `ThreatDef`
## (docs/ARCHITECTURE.md 5.10). The tier states one `Modifier` row per thing it changes; this
## record is what the simulation reads, one plain number per kind.
##
## Every field here is neutral until a tier states it: the multipliers are 1.0, the hand is the
## balance's own, and no wave carries an elite. That is what keeps a run at a tier with no
## modifiers byte identical to the run before modifiers existed (test_sim_timeline,
## test_determinism), and it is why a consumer can read its field unconditionally.
##
## One field per kind, and one consumer per field, because a number with two homes is a number
## that drifts (agents.md 1.5):
##
## | Kind | Field | Consumer |
## |---|---|---|
## | `loot` | `loot` | `BalanceMath.enemy_stats_into`: what a kill is worth |
## | `hp` | `hp` | `BalanceMath.enemy_stats_into`: a spawn's health |
## | `speed` | `speed` | `BalanceMath.enemy_stats_into`: a spawn's speed |
## | `boss` | `boss_hp` | `BalanceMath.enemy_stats_into`: a boss's health |
## | `count` | `count` | `Waves.count_mult`: how many enemies a wave holds |
## | `castle` | `castle` | `Sim._apply_castle_cards`: the castle's ceiling |
## | `cost` | `cost` | `Pads.cost_of`: a plot's price |
## | `mage` | `mage_share`, `mage_heal`, `mage_target` | `BalanceMath.pick_enemy_kind`, `Enemies.shaman_cast` |
## | `offers` | `offer_hand`, `offer_reroll` | `Cards.draw`, `Cards.reroll_price` |
## | `clear_heal` | `clear_heal` | `Waves.update_waves`: the heal after a cleared wave |
## | `castle_damage` | `castle_damage` | `Enemies.update_enemies`: what a hit costs the castle |
## | `elite` | `elite_hp`, `elite_waves`, `elite_target` | `Waves.spawn_elite` |
##
## The kinds name no content id: a modifier that needs to point at an enemy kind uses its
## `target` field, which is data (agents.md 1.2).

## Coins a kill is worth, on top of the kind's own `value_mult` (Lean Pockets, -10%).
var loot: float = 1.0
## Health of everything that spawns (Thick Hides, +10%).
var hp: float = 1.0
## Walk speed of everything that spawns (Fast March, +10%).
var speed: float = 1.0
## Health of a boss, mini boss and final (Warlord's Wrath, +50%).
var boss_hp: float = 1.0
## Enemies a wave holds, applied on top of the deck's own multiplier and its cap (Swarm, +20%).
var count: float = 1.0
## The castle's ceiling, applied once at create (Brittle Wall, -20%).
var castle: float = 1.0
## Every plot's price, applied in the one function that prices a plot (Tax Collector, +15%).
var cost: float = 1.0
## The castle's heal after a cleared wave, as a multiplier (Brittle Wall: halved).
var clear_heal: float = 1.0
## The damage the castle takes from each hit, as a multiplier (Warlord's Wrath: +10%).
var castle_damage: float = 1.0
## Share of the kind `mage_target` in the spawn roll, and the heal share that kind heals with
## (Veteran Mages: share x2, heal 25%). A heal of 0 leaves `Balance.shaman_pct` in charge.
var mage_share: float = 1.0
var mage_heal: float = 0.0
var mage_target: StringName = &""
## Cards in a hand, and the price of a reroll (Meager Offers: hand 3 to 2, reroll x2). A hand
## of 0 leaves `Balance.hand_size` in charge.
var offer_hand: int = 0
var offer_reroll: float = 1.0
## The elite escort a tier fields (Elite Escorts): its health multiplier, the kind it is, and
## the waves it arrives on. No waves means no escort.
var elite_hp: float = 1.0
var elite_target: StringName = &""
var elite_waves: Array[int] = []


## The modifiers of one tier. The single `modifier` slot is the older shape of the same thing
## and is read first, so a tier file written before a tier could state two rows keeps working.
static func from_def(def: ThreatDef) -> ThreatMods:
	var mods := ThreatMods.new()
	if def == null:
		return mods
	if def.modifier != null:
		mods.apply(def.modifier)
	for row in def.modifiers:
		mods.apply(row)
	return mods


## Fold one row into the record. Two rows of one kind multiply, so a tier that states the same
## kind twice gets the product instead of one silently winning.
func apply(row: Modifier) -> void:
	if row == null:
		return
	match row.kind:
		Modifier.Kind.LOOT:
			loot *= row.value
		Modifier.Kind.HP:
			hp *= row.value
		Modifier.Kind.SPEED:
			speed *= row.value
		Modifier.Kind.BOSS:
			boss_hp *= row.value
		Modifier.Kind.COUNT:
			count *= row.value
		Modifier.Kind.CASTLE:
			castle *= row.value
		Modifier.Kind.COST:
			cost *= row.value
		Modifier.Kind.CLEAR_HEAL:
			clear_heal *= row.value
		Modifier.Kind.CASTLE_DAMAGE:
			castle_damage *= row.value
		Modifier.Kind.MAGE:
			mage_share *= row.value
			if row.value2 > 0.0:
				mage_heal = row.value2
			mage_target = row.target
		Modifier.Kind.OFFERS:
			if row.value >= 1.0:
				offer_hand = int(row.value)
			if row.value2 > 0.0:
				offer_reroll *= row.value2
		Modifier.Kind.ELITE:
			elite_hp *= row.value
			elite_target = row.target
			elite_waves = row.at_waves.duplicate()
