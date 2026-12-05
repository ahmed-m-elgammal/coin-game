class_name WeaponDef
extends Resource
## One of a hero's two weapons (docs/ARCHITECTURE.md 5.5).

enum Kind {
	SWORD,
	BOW,
	FLASK,
	FALCON,
}

@export var kind: Kind = Kind.SWORD
@export var damage: float = 0.0
@export var range: float = 0.0
@export var cooldown: float = 0.0
@export var splash: float = 0.0
@export var cleave_radius: float = 0.0
@export var projectile_scene: String = ""
