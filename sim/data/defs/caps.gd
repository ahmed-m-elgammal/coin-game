class_name Caps
extends Resource
## The multiplicative pile's ceilings (docs/ARCHITECTURE.md 5.2, agents.md 1.5).
##
## Each cap is enforced in the one function that owns its consumer, never at a call site and
## never by tuning the numbers down by hand.

@export var damage_product: float = 3.5
@export var loot_mult: float = 1.6
@export var cost_floor: float = 0.25
@export var tool_spend_share: float = 0.08
@export var hero_level_mult: float = 1.6
@export var wolf_increment: float = 0.96
@export var last_stand_cap: float = 0.8
@export var enemy_count_mult: float = 1.8
## The ceiling on what one blood pact card may add to all damage (bible 3.11).
@export var blood_pact_cap: float = 2.1
