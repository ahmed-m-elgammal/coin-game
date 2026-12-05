class_name PadDef
extends ContentDef
## A pad ring: where the plots are and what each one does (docs/ARCHITECTURE.md 5.10).
## A RunDef names one by id; a run with a different ring is a new file here.

@export var pads: Array[PadEntry] = []
