class_name ToolDef
extends ContentDef
## A one-shot tool the player buys during a run (docs/ARCHITECTURE.md 5.9, ASSETS 9).
##
## Price is data plus a bench assertion: all charges together land between 3.5% and 7% of a
## run's income, and the run's total tool spend cannot exceed Caps.tool_spend_share.

@export var name_key: String = ""
@export var desc_key: String = ""
@export var rarity: CardDef.Rarity = CardDef.Rarity.COMMON
@export var unlock_tier: int = -1
## 1 to 3 charges per run.
@export var charges: int = 1
@export var price_base: int = 0
@export var price_per_wave: int = 0
@export var effect: ToolEffect = null
## The row's icon, from a committed asset (ASSETS 9). Empty is allowed and means the row shows
## the tool's name alone; it is never a placeholder invented at draw time.
@export var icon_path: String = ""
