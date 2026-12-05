class_name PropKind
extends Resource
## One scenery group: how many of it to place, in which ring, at what scale range.
##
## Props are scenery, not content: they have no id, no name and no unlock, so they live on
## Balance next to the rest of the clearing's layout rather than in data/props/.

@export var models: Array[StringName] = []
@export var count: int = 0
## Inner and outer radius of the ring the group is scattered in, in tiles.
@export var r0: float = 0.0
@export var r1: float = 0.0
@export var s0: float = 1.0
@export var s1: float = 1.0
