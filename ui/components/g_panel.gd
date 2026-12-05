class_name GPanel
extends PanelContainer
## A dark rounded panel. `inset` uses the sunken fill, for a panel inside a panel.

@export var inset := false:
	set(v):
		inset = v
		theme_type_variation = &"PanelInset" if v else &"PanelCard"


func _init() -> void:
	theme_type_variation = &"PanelCard"
