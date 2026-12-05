class_name Perf
extends Resource
## The mobile budget, as data so a device profile can override it without a code change
## (docs/ARCHITECTURE.md 5.11, 12). Data applies max_fps and shadow_atlas_size at boot.

@export var scenery_sectors: int = 12
@export var species_per_sector: int = 3
@export var max_pooled_enemies: int = 120
@export var max_pooled_coins: int = 4000
## How many coins may be drawn at once; the rest stay in the pool until one is picked up.
@export var coin_visible_cap: int = 400
## Beyond this distance in tiles a damage label is not drawn at all.
@export var label_max_distance: float = 18.0
@export var shadow_atlas_size: int = 1024
@export var max_fps: int = 60
## The frame budget the battery saver setting asks for (T7.3, T17.1).
@export var battery_saver_fps: int = 30
