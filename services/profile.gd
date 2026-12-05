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
## Today's quests (docs/META.md 7): the local date they were rolled for, their ids, the count
## each has reached, and the ones already paid. All empty until the first roll.
var quest_day: String = ""
var quest_ids: Array = []
var quest_progress: Dictionary = {}
var quest_claimed: Array = []
## True when the file did not exist or had to be replaced: nothing to save yet.
var pristine: bool = true


## Everything the end-of-run screen needs, in one read (`Game.last_payout`): what the run paid,
## the wallet after it, and what it opened. `Services.bank_run` fills the money part, and
## `Game` adds the run facts and the unlocks, which need the registry.
class Payout extends RefCounted:
	var outcome: StringName = &""
	var tier: int = 0
	var waves_cleared: int = 0
	## The wallet after this run.
	var gold_after: int = 0
	## Copies now held, by id, for the ids this run paid.
	var copies_after: Dictionary = {}
	## Cards and heroes this run opened, sorted. Empty when nothing new.
	var unlocked: Array = []
	## The highest cleared tier after this run, and whether this run raised it.
	var cleared_tier_after: int = -1
	var tier_opened: bool = false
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
		payout.copies_after[id] = int(copies[String(id)])
	if bonus_applied:
		loss_bonus = false
	if won:
		payout.tier_opened = tier > cleared_tier
		cleared_tier = maxi(cleared_tier, tier)
	else:
		loss_bonus = true
	payout.gold_after = gold
	payout.cleared_tier_after = cleared_tier
	banked.append(run_key)
	while banked.size() > BANKED_KEEP:
		banked.pop_front()
	pristine = false
	return payout


## Pay a finished quest: the gold and the split copies, once. The caller has checked
## (`Quests.check_claim`).
func claim_quest(id: StringName, gold_paid: int, copy_split: Dictionary) -> void:
	quest_claimed.append(String(id))
	gold += gold_paid
	for cid in copy_split:
		copies[String(cid)] = copies_of(cid) + int(copy_split[cid])
	pristine = false


## Pay for one level of `id`: take the gold and the copies and raise the level. The caller has
## already checked (`Leveling.check`); this refuses, and changes nothing, if the wallet is short.
func level_up(id: StringName, gold_cost: int, copy_cost: int) -> bool:
	if gold < gold_cost or copies_of(id) < copy_cost:
		return false
	gold -= gold_cost
	copies[String(id)] = copies_of(id) - copy_cost
	levels[String(id)] = level_of(id) + 1
	pristine = false
	return true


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
		"quest_day": quest_day,
		"quest_ids": quest_ids,
		"quest_progress": quest_progress,
		"quest_claimed": quest_claimed,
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
	p.quest_day = String(d.get("quest_day", ""))
	for key in ["quest_ids", "quest_claimed"]:
		var list_src: Variant = d.get(key, [])
		if list_src is Array:
			for id in list_src:
				if key == "quest_ids":
					p.quest_ids.append(StringName(String(id)))
				else:
					p.quest_claimed.append(String(id))
	var prog_src: Variant = d.get("quest_progress", {})
	if prog_src is Dictionary:
		for id in prog_src:
			p.quest_progress[String(id)] = maxi(0, int(prog_src[id]))
	p.pristine = false
	return p
