class_name HeroDef
extends ContentDef
## A playable hero (docs/ARCHITECTURE.md 5.5). Eight in the roster; the Rogue starts.

@export var name_key: String = ""
@export var desc_key: String = ""
@export var icon_path: String = ""
## -1 for the Rogue, the start; else the tier whose clear unlocks the hero.
@export var unlock_tier: int = -1
@export var scene_path: String = ""
@export var sword: WeaponDef = null
@export var alt: WeaponDef = null
## Tiles per second, 4.0 to 4.6 in the roster.
@export var speed: float = 4.4
@export var magnet_radius: float = 1.8
## Granted at hero_passive_level (4).
@export var passive: HeroPerk = null
## Granted at hero_active_level (7), on the active_cooldown timer.
@export var active: HeroPerk = null
