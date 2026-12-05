class_name ViewportPolicy
extends Node
## The one scaling policy (game-ui-ux skill, step 3): every screen is laid out against a design
## size, and `expand` keeps that size and gives the extra room to whichever axis a device has
## more of.
##
## The design size follows the window's orientation. Landscape is the game's shape (a
## phone on its side), so a window wider than tall uses it. A window taller than wide uses the
## same two numbers turned round, so a phone held upright, a rotated tablet or a narrow desktop
## window keeps readable text instead of scaling the landscape design down to fit the width.
##
## It is recomputed when the window resizes, never per frame.

##
## The design aspect is the narrowest phone in common use (16:9, 667x375), not the widest. Every
## wider device then keeps the UI at the same size and gains board width, where a design taken
## from a long phone would shrink the UI on a 16:9 one.
const LANDSCAPE := Vector2i(667, 375)
const PORTRAIT := Vector2i(375, 667)

var _window: Window = null


## The design size for a window of `size` pixels.
static func design_for(size: Vector2) -> Vector2i:
	return LANDSCAPE if size.x >= size.y else PORTRAIT


func _ready() -> void:
	_window = get_window()
	if _window == null:
		return
	_window.size_changed.connect(apply)
	apply()


func apply() -> void:
	if _window == null:
		return
	var design := design_for(Vector2(_window.size))
	if _window.content_scale_size != design:
		_window.content_scale_size = design
