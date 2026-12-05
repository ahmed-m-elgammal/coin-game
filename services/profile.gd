class_name Profile
extends RefCounted
## The player's saved progress (docs/META.md 6): the wallet, the levels, the deck. Plain data
## with a dictionary round trip, so a test needs no file and no scene tree. The one thing that
## writes it is `ProfileStore`, and the one thing that owns the live instance is `Services`.
##
## What it never holds: anything from inside a run. A run in progress is T17.2.

## Newest run keys kept for the once-only banking check. A key older than this can no longer be
## replayed in practice, and the list stays small enough to save every time.
const BANKED_KEEP := 32

var gold: int = 0
## Copies by content id (cards and heroes share one table: an id is unique across both).
var copies: Dictionary = {}
## Level by content id. A missing id is level 1.
var levels: Dictionary = {}
var deck: Array = []
var hero: StringName = &""
## The highest threat tier cleared, -1 before the first clear.
var cleared_tier: int = -1
## True after a loss, until the next run's gold has been paid with the bonus.
var loss_bonus: bool = false
## Run keys already banked, oldest first.
var banked: Array = []
## True when the file did not exist or had to be replaced: nothing to save yet.
var pristine: bool = true


## What a banked run changed, for the end-of-run screen.
class Payout extends RefCounted:
	var gold: int = 0
	var copies: Dictionary = {}
	var copies_total: int = 0
	var first_clear: bool = false
	var bonus_applied: bool = false
	var already_banked: bool = false


func level_of(id: StringName) -> int:
	return int(levels.get(String(id), 1))


func copies_of(id: StringName) -> int:
	return int(copies.get(String(id), 0))


## True when this run key has already paid out.
func has_banked(run_key: String) -> bool:
	return banked.has(run_key)


## Pay a finished run into the wallet, once. `gold_paid` and `copy_split` come from `Rewards`.
## A second call with the same key changes nothing and says so. The loss bonus is consumed by
## the run that pays it, and a loss arms it for the next one.
func bank(run_key: String, gold_paid: int, copy_split: Dictionary, won: bool, tier: int, first_clear: bool, bonus_applied: bool) -> Payout:
	var payout := Payout.new()
	if has_banked(run_key):
		payout.already_banked = true
		return payout
	gold += gold_paid
	payout.gold = gold_paid
	payout.first_clear = first_clear
	payout.bonus_applied = bonus_applied
	for id in copy_split:
		var n: int = int(copy_split[id])
		copies[String(id)] = int(copies.get(String(id), 0)) + n
		payout.copies[id] = n
		payout.copies_total += n
	if bonus_applied:
		loss_bonus = false
	if won:
		cleared_tier = maxi(cleared_tier, tier)
	else:
		loss_bonus = true
	banked.append(run_key)
	while banked.size() > BANKED_KEEP:
		banked.pop_front()
	pristine = false
	return payout


func to_dict() -> Dictionary:
	return {
		"schema_version": DataSchema.SCHEMA_VERSION,
		"gold": gold,
		"copies": copies,
		"levels": levels,
		"deck": deck,
		"hero": String(hero),
		"cleared_tier": cleared_tier,
		"loss_bonus": loss_bonus,
		"banked": banked,
	}


## Read a dictionary the store has already version-checked. Missing keys keep their defaults,
## and a wrong type is dropped rather than trusted.
static func from_dict(d: Dictionary) -> Profile:
	var p := Profile.new()
	p.gold = maxi(0, int(d.get("gold", 0)))
	p.cleared_tier = int(d.get("cleared_tier", -1))
	p.loss_bonus = bool(d.get("loss_bonus", false))
	p.hero = StringName(String(d.get("hero", "")))
	for key in ["copies", "levels"]:
		var src: Variant = d.get(key, {})
		if src is Dictionary:
			var dst: Dictionary = {}
			for id in src:
				dst[String(id)] = maxi(0, int(src[id]))
			p.set(key, dst)
	var deck_src: Variant = d.get("deck", [])
	if deck_src is Array:
		for id in deck_src:
			p.deck.append(StringName(String(id)))
	var banked_src: Variant = d.get("banked", [])
	if banked_src is Array:
		for k in banked_src:
			p.banked.append(String(k))
	p.pristine = false
	return p
