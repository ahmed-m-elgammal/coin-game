class_name RewardDef
extends Resource
## What finishing a run pays (docs/ARCHITECTURE.md 5.10).

@export var gold: int = 0
@export var card_copies: int = 0
@export var chest_tier: int = 0
## A tool the run hands over on a first clear; empty for none.
@export var tool: StringName = &""
