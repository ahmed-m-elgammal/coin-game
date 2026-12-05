class_name GPanel
extends PanelContainer
## A dark rounded panel. `soft` uses the lighter fill, for a panel inside a panel.

@export var soft := false:
	set(v):
		soft = v
		theme_type_variation = &"PanelSoft" if v else &"PanelDark"


func _init() -> void:
	theme_type_variation = &"PanelDark"
