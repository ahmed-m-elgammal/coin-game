class_name Modifier
extends Resource
## The one thing a threat tier changes (docs/ARCHITECTURE.md 5.10).
##
## What each kind's numbers mean, and where the run reads them. `ThreatMods` is the record the
## simulation reads; this resource is the shape the tier file states.
##
## | Kind | `value` | `value2` | `target` | `at_waves` |
## |---|---|---|---|---|
## | `loot` | coin multiplier | | | |
## | `hp` | health multiplier | | | |
## | `count` | wave size multiplier | | | |
## | `speed` | speed multiplier | | | |
## | `castle` | castle ceiling multiplier | | | |
## | `cost` | plot price multiplier | | | |
## | `mage` | share multiplier | the heal share that kind heals with | the enemy kind | |
## | `elite` | the escort's health multiplier | | the enemy kind | the waves it arrives on |
## | `offers` | cards in a hand | the reroll price multiplier | | |
## | `boss` | boss health multiplier | | | |
## | `clear_heal` | multiplier on the castle's heal after a cleared wave (Brittle Wall, x0.5) | | | |
## | `castle_damage` | multiplier on the damage the castle takes from a hit (Warlord's Wrath, x1.1) | | | |

enum Kind {
	LOOT,
	HP,
	COUNT,
	SPEED,
	CASTLE,
	COST,
	MAGE,
	ELITE,
	OFFERS,
	BOSS,
	CLEAR_HEAL,
	CASTLE_DAMAGE,
}

@export var kind: Kind = Kind.HP
@export var value: float = 1.0
## What the value applies to, for the kinds that need to name a thing.
@export var target: StringName = &""
## The second number of a kind that needs two: the heal share for `mage`, the reroll price
## multiplier for `offers`. 0 leaves the balance's own value in charge.
@export var value2: float = 0.0
## The waves a wave-shaped kind lands on. Only `elite` uses it today: the waves its escort
## arrives on.
@export var at_waves: Array[int] = []
