class_name GIconButton
extends GButton
## Square button with an icon (a texture), same press feel as GButton.

static func icon_make(tex: Texture2D, px: float = UiTokens.TOUCH) -> GIconButton:
	var b := GIconButton.new()
	b.kind = GButton.Kind.SECONDARY
	b.icon = tex
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(px, px)
	return b
