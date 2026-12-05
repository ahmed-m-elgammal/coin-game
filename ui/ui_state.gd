class_name UiState
extends RefCounted
## The one piece of state the screens share: whether a screen is on top of the board.
##
## While a screen is up, the stick must not steer and a tap must not build: the card sheet,
## the title and the run end screen all pause play, and a thumb that lands on the sheet must
## not also walk the hero (T6.2, T6.3). The screens set it in one place and the two input
## paths read it, so there is no third copy of the rule.
##
## Static rather than an autoload because it is UI state, not a service, and because a test
## can set it without a scene tree.

## True while a full screen panel (title, card sheet, run end) is on top of the board.
static var modal_open: bool = false


## Back to the default, for a test or a fresh boot.
static func reset() -> void:
	modal_open = false
