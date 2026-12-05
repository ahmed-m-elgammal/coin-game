## Game: the run lifecycle, and the owner of the current SimState.
##
## The UI sends intents here (Game.start_run(run_id, threat_tier, seed), Game.pick_card
## (index)) and reads nothing else. The simulation lives in sim/ and never sees this
## node, which is what lets the bench play a whole run with no scene tree.
##
## Stub. Run start, end states and card offers are E4 (T4.1, T4.2); the between-run loop
## is E13. Until then there is no run and no SimState.
extends Node
