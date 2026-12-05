## Data: the content registry, and the only way anything reads content.
##
## Scans res://data/ by category, instantiates every resource as its Def class,
## validates it against the rules in docs/ARCHITECTURE.md section 6, then freezes the
## registry. Nothing reloads at runtime. Game refuses to start a run before the registry
## is loaded.
##
## Stub. The Def classes, the registry, the validator and the effect field table are
## E3 (T3.1 to T3.5). Until they exist this autoload holds no content and emits nothing.
## The document calls the frozen signal Data.ready; Node already owns a signal of that
## name, so it is called loaded here. T3.2 either keeps this name or renames the document.
extends Node

## Emitted once the registry is loaded, validated and frozen.
signal loaded
