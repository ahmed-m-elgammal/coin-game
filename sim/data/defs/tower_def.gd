class_name TowerDef
extends ContentDef
## A tower (docs/ARCHITECTURE.md 5.8, docs/ASSETS.md 8).
##
## Level scaling is one rule for the whole ladder (Balance.tower_dmg_mult, tower_cd_mult,
## tower_range_add), not a number per level per tower. Banner and Frost are the two
## exceptions and they say so with `max_levels` and `slow_scales_with_level`.
##
## The four `*_mod` fields name effect fields from the registry, not cards: they are how a
## tower says which multiplier applies to which of its numbers (V5 checks them).

@export var name_key: String = ""
@export var icon_path: String = ""
@export var unlock_tier: int = -1
## Run coins, the build-menu price. A pad may override it (PadEntry.cost).
@export var cost: int = 0
## Tiles.
@export var range: float = 0.0
## The Mortar's dead zone; 0 for every other tower.
@export var min_range: float = 0.0
@export var cooldown: float = 0.0
@export var damage: float = 0.0
## Splash radius in tiles; 0 is a single-target tower.
@export var splash: float = 0.0
@export var pierce: int = 0
@export var chain_count: int = 0
## Banner: what it adds to towers in its radius.
@export var aura_damage_mult: float = 0.0
@export var aura_rate_mult: float = 0.0
@export var aura_radius: float = 0.0
## Frost: how far it slows, and whether the slow follows the tower's level.
@export var slow_factor: float = 0.0
@export var slow_floor: float = 0.0
@export var slow_scales_with_level: bool = false
## Watchtower: reveals a submerged Burrower.
@export var reveal_burrow: bool = false
## 7 for every tower except Banner (2).
@export var max_levels: int = 7
## One scene per level, exactly max_levels of them (V12).
@export var level_scenes: Array[String] = []
## One baked mesh per level, written by tools/merge_static.gd.
@export var baked_meshes: Array[String] = []

# --- the port's projectile block ------------------------------------------------------
## Tiles per second the projectile travels.
@export var projectile_speed: float = 12.0
## Projectiles per volley at level 1.
@export var muzzle_count: int = 1
## Arc height in tiles; 0 is a flat shot.
@export var arc: float = 0.0
## Sfx key from data/i18n and assets/audio/sfx.
@export var sfx: StringName = &""
@export var hits_flyers: bool = true
## Effect fields this tower reads. Empty means none. `damage_mod` and `boss_mod` travel with
## the shot, so the card's multiplier lands on the enemy the shot hits (T8.1).
@export var rate_mod: StringName = &""
@export var splash_mod: StringName = &""
@export var damage_mod: StringName = &""
@export var boss_mod: StringName = &""
## The range multiplier for this tower's line: the archer names `archer_range`, a tower with
## no line of its own leaves it empty and only `tower_range` moves it (T8.1).
@export var range_mod: StringName = &""
## The field this tower's rate scales with per tower of the same line on the field: the
## archer names `archer_rate_per_tower` (Arrow Cart), which is capped in CardMods (T8.1).
@export var per_tower_mod: StringName = &""
## Archer: every N shots fires a rain of arrows.
@export var arrow_rain: bool = false
