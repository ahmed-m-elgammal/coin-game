class_name Phase
extends Resource
## One stage of a boss whose mechanic is `phases` (docs/ARCHITECTURE.md 5.7).

## Health fraction this phase starts at: 0.66 is the phase that begins at two thirds.
@export var at: float = 1.0
## Not read by the simulation: the bible never says what a phase does to health, so the field
## waits for a definition (docs/ARCHITECTURE.md 5.7).
@export var hp_mult: float = 1.0
@export var speed_mult: float = 1.0
@export var damage_mult: float = 1.0
## What the boss gains on entering this phase: any mechanic but `phases` (the Usurper's shield
## at 100%, summon at 60%, aura at 30%). Empty means the phase only scales speed and damage.
@export var mechanics: Array[Mechanic] = []
