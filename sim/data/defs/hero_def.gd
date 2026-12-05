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
## Which of the two weapons the hero leads with. SWORD is the roster's shape: it swings inside
## `sword_range` and shoots beyond it. BOW shoots at every range and never swings, which is what
## makes a bow hero a hero and not a reskin. One field, read in one place (`PlayerSim._attack`).
@export var primary: WeaponDef.Kind = WeaponDef.Kind.SWORD
## Tiles per second, 4.0 to 4.6 in the roster.
@export var speed: float = 4.4
@export var magnet_radius: float = 1.8
## The hero's level 1 signature, the mechanic it is picked for (T9.2). Consumed in
## `sim/hero_perks.gd`, one function per kind.
@export var signature: HeroPerk = null
## Granted at hero_passive_level (4).
@export var passive: HeroPerk = null
## Granted at hero_active_level (7), on the active_cooldown timer.
@export var active: HeroPerk = null
## Whether the run shows the active button for this hero at all. The playtest verdict on the
## button is not settled (D9), so the control is data: a hero with this off keeps its active
## unreachable and the HUD builds no button for it.
@export var active_button: bool = true
