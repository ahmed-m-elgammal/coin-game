class_name ContentDef
extends Resource
## The base every content resource shares: an id and the schema version it was written for.
##
## `id` is camelCase and the file is its snake_case form, so `sharpArrows` lives in
## `data/cards/sharp_arrows.tres` (docs/ARCHITECTURE.md 5, V1). Ids are StringName because a
## registry lookup is a hash and a typo shows up in a diff.
##
## This class holds no game number. It is the shape of content, which is the only thing
## sim/data/ owns (agents.md section 3).

@export var id: StringName = &""

## The schema this file was written for, compared to DataSchema.SCHEMA_VERSION at load (V20).
## Bumped only when a change can invalidate a saved profile (agents.md 2.2 step 7).
@export var schema_version: int = 1
