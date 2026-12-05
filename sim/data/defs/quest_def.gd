class_name QuestDef
extends ContentDef
## A daily quest (docs/META.md 7, slice 6): count something across finished runs, get paid when
## the count reaches `target`. Which of the pool is the day's three is `Quests.pick`.

## What counts. Appended only, so a saved quest keeps its meaning.
enum Kind {
	PLAY_RUNS,    ## one per finished run
	WIN_RUNS,     ## one per won run
	CLEAR_WAVES,  ## waves cleared, summed over runs
	KILL_BOSS,    ## one per run in which the final boss died
	KILL_ENEMIES, ## enemies killed, summed over runs
}

@export var name_key: String = ""
@export var kind: Kind = Kind.PLAY_RUNS
@export var target: int = 1
## Runs below this threat tier do not count.
@export var min_tier: int = 0
@export var gold: int = 0
@export var copies: int = 0
