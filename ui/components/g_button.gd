class_name GButton
extends Button
## The kit's button. `kind` picks a Theme variation (Primary, Secondary, Danger); the face
## sinks and squashes on press, driven by PRESS_SECONDS. Text is a Loc key.

enum Kind { PRIMARY, SECONDARY, DANGER }

@export var kind: Kind = Kind.PRIMARY:
	set(v):
		kind = v
		theme_type_variation = [&"BtnPrimary", &"BtnSecondary", &"BtnDanger"][v]
@export var text_key := "":
	set(v):
		text_key = v
		if v != "":
			UiKit.used_keys.append(v)
			text = Loc.key(v)

## Seconds the squash takes (feel pass may retune).
const PRESS_SECONDS := 0.07

var _tween: Tween = null


static func make(key: String, button_kind: Kind = Kind.PRIMARY) -> GButton:
	var b := GButton.new()
	b.kind = button_kind
	b.text_key = key
	return b


func _init() -> void:
	theme_type_variation = &"BtnPrimary"
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0.0, UiTokens.TOUCH)
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _ready() -> void:
	pivot_offset = size * 0.5
	resized.connect(func(): pivot_offset = size * 0.5)
	button_down.connect(func(): _squash(0.95))
	button_up.connect(func(): _squash(1.0))


func _squash(to: float) -> void:
	if disabled:
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2(to, to), PRESS_SECONDS)
