class_name EnemyDef
extends ContentDef
## One enemy kind (docs/ARCHITECTURE.md 5.6, docs/ASSETS.md 6).
##
## The multipliers are on that wave's warrior, so the wave curve stays one rule and a new
## enemy is a data file. `roll_rank` is the port's spawn-roll order: rows with rank > 0 take
## part in the kind roll, the single row with rank 0 is what every roll falls through to.

enum Target {
	CASTLE,
	TOWER,
}

@export var name_key: String = ""
@export var icon_path: String = ""
@export var scene_path: String = ""
## The threat tier this kind belongs to, 0 to 10.
@export var tier: int = 0
## First wave it can appear in a run.
@export var from_wave: int = 1
@export var hp_mult: float = 1.0
@export var speed_mult: float = 1.0
@export var value_mult: float = 1.0
## Body radius in tiles.
@export var radius: float = 0.3
## Damage per hit at the castle.
@export var damage: float = 1.0
## Starting share of a wave, and how fast that share grows per wave past `from_wave`.
@export var share_start: float = 0.0
@export var share_growth: float = 0.0
@export var share_max: float = 0.0
## Skips solids and pads.
@export var flying: bool = false
## Height off the ground in tiles: where a shot aimed at it lands. A flyer is above 0.
@export var fly_height: float = 0.0
## Flat reduction per hit. Read once, in Enemies.apply_hit, where the card fields that cut it
## (armour_pierce, armour_strip, armour_reduce) are applied (T8.1).
@export var armour: int = 0
## True for the raised and the grave kinds, so `undead_dmg` has something to read without a
## branch on an id (T8.1).
@export var undead: bool = false
@export var target: Target = Target.CASTLE
@export var behaviours: Array[Behaviour] = []
## The port's shaman cast: heals the enemies near it every `Balance.shaman_every` seconds.
@export var casts_heal: bool = false
## 0 means "the kind every roll falls through to"; 1 and up is the roll order.
@export var roll_rank: int = 0
