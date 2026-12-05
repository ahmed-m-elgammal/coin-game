class_name Behaviours
extends RefCounted
## What an enemy's `Behaviour` rows do (docs/ARCHITECTURE.md 5.6). The consumer branches on
## the behaviour's `kind`, never on the enemy's id (agents.md 1.2).
##
## `dress` copies the numbers a step reads onto the enemy record once, at spawn, so the step
## reads a field and allocates nothing. A kind an enemy does not carry leaves its fields at
## their neutral zero, which is what keeps a run with none of these byte identical.
##
## | Kind | `value` | Fields on the record | Consumer |
## |---|---|---|---|
## | `leech` | share of the castle damage it deals that it heals back | `leech` | `Enemies.update_enemies`, at the castle hit |
## | `slow_immune` | the speed factor slows cannot cut it below | `slow_floor` | `Enemies.update_enemies`, in the walk |


## Copy the behaviours of one kind onto a freshly spawned record.
static func dress(e: SimState.EnemyState, def: EnemyDef) -> void:
	for b in def.behaviours:
		if b == null:
			continue
		match b.kind:
			Behaviour.Kind.LEECH:
				e.leech = b.value
			Behaviour.Kind.SLOW_IMMUNE:
				e.slow_floor = b.value
