class_name CardMods
extends RefCounted
## Everything the deck changes, as numbers the systems read (port plan 1.4, ARCHITECTURE 5.4).
##
## E2 ships the identity set only: no cards exist yet, so every multiplier is 1 and every
## count is 0, and the systems already read their values through the same field names the
## effect registry will publish. T3.4 and E8 fill this from data; nothing in sim/ branches on
## a card id, so that change stays inside this file.

## Neutral value of every field. 1 is "no change" for a multiplier, 0 for a count.
const NEUTRAL := {
	&"all_dmg": 1.0,
	&"archer_dmg": 1.0,
	&"archer_rate": 1.0,
	&"arrow_rain": 0.0,
	&"boss_dmg": 1.0,
	&"cannon_boss": 1.0,
	&"cannon_splash": 1.0,
	&"cart": 0.0,
	&"clear_heal": 0.0,
	&"enemy_count": 1.0,
	&"fly_dmg": 1.0,
	&"interest": 0.0,
	&"loot": 1.0,
	&"mage_heal": 1.0,
	&"magnet": 1.0,
	&"moat_slow": 1.0,
	&"move_speed": 1.0,
	&"oil": 0.0,
	&"pierce": 0.0,
	&"sword_dmg": 1.0,
	&"tower_range": 1.0,
	&"whirlwind": 0.0,
	&"wolf_boss": 1.0,
	&"wolf_dmg": 1.0,
}

var values: Dictionary = {}


func _init(source: Dictionary = {}) -> void:
	values = NEUTRAL.duplicate()
	for key in source:
		values[key] = float(source[key])


## The multiplier or count for one effect field. A field the deck does not touch keeps its
## neutral value, so a system can read any documented field without a null check.
func get_field(field: StringName) -> float:
	return float(values.get(field, NEUTRAL.get(field, 1.0)))


## True when the deck actually moves this field. Used to skip a whole rule cheaply.
func has_field(field: StringName) -> bool:
	return get_field(field) != float(NEUTRAL.get(field, 1.0))
