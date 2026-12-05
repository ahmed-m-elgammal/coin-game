class_name RunDef
extends ContentDef
## A run definition: what a "chapter" means in this project (docs/ARCHITECTURE.md 5.10).
## Adding one is a data file plus, if it uses a different pad ring, a PadDef.

enum ModifierSource {
	FIXED,       ## one threat tier for the whole run
	ESCALATING,  ## the tier climbs with the wave
	DAILY,       ## the tier comes from the daily seed
}

@export var name_key: String = ""
@export var waves: int = 20
@export var mini_boss_waves: Array[int] = []
@export var boss_wave: int = 20
@export var offer_waves: Array[int] = []
## Which offer (1 is the first) may draw one card from outside the deck, out of the cards the
## player owns. 0 means none: every offer comes from the deck (docs/META.md 3, slice 3b).
@export var wild_offer: int = 0
@export var threat_tiers: Array[int] = []
## The pad ring this run builds on.
@export var pad_layout: StringName = &""
@export var starting_coins: int = 0
@export var starting_build: Array[StringName] = []
@export var reward: RewardDef = null
@export var modifier_source: ModifierSource = ModifierSource.FIXED
