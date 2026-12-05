class_name Loc
extends RefCounted
## The two things a screen does with text, in one place (agents.md 5).
##
## `key` is the only way a screen turns a translation key into words: it translates and
## interpolates in one call, so no screen concatenates a number into a sentence and no screen
## mixes `%s` with `format`. `num` is the only way a number becomes text.
##
## Static, and not an autoload, so a test can call it with no scene tree.

## Translate a key, then fill its `{placeholders}`. An unknown key comes back as the key
## itself, which is what makes `test_ui.gd`'s "every key resolves" check possible.
static func key(text_key: String, params: Dictionary = {}) -> String:
	var text: String = TranslationServer.translate(text_key)
	if params.is_empty():
		return text
	return text.format(params)


## A number as a player reads it: rounded to a whole, no decimals, no grouping (a coin count
## that changes width while it counts is worse than one that is long).
static func num(value: float) -> String:
	return str(roundi(value))


## A signed percentage, for a card's effect line: 0.2 becomes "+20%".
static func pct(fraction: float) -> String:
	return "%+d%%" % roundi(fraction * 100.0)
