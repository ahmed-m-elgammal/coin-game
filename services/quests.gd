class_name Quests
extends RefCounted
## The daily quests (docs/META.md 7, slice 6): which of the pool a day offers, how a finished run
## moves them, and what one is worth. Pure functions over `Profile` and the registry, so a test
## needs no scene. `Services` is the one thing that calls the writing ones.
##
## The day is the device's local date, a string like "2026-12-05". That is the design: single
## player and offline, so setting the clock back replays a day and forward re-rolls it. It is
## accepted because the rewards are the ordinary ones and nothing here is a purchase.


## The day's quest ids: `Balance.daily_quest_count` ids from the sorted pool, in an order that
## depends on the date and nothing else, so the same date always offers the same quests.
static func pick(reg: DataRegistry, day: String) -> Array[StringName]:
	var pool: Array[StringName] = reg.ids("quests")
	var out: Array[StringName] = []
	if pool.is_empty() or day == "":
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = day.hash()
	var ids: Array[StringName] = pool.duplicate()
	for i in range(ids.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: StringName = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp
	for i in mini(reg.balance.daily_quest_count, ids.size()):
		out.append(ids[i])
	return out


## Start `day` if the profile is on another one: new picks, no progress, nothing claimed.
## Returns true when it changed anything.
static func roll(profile: Profile, reg: DataRegistry, day: String) -> bool:
	if profile.quest_day == day:
		return false
	profile.quest_day = day
	profile.quest_ids = pick(reg, day)
	profile.quest_progress = {}
	profile.quest_claimed = []
	profile.pristine = false
	return true


## How much one finished run adds to one quest. `summary` is the dictionary `Game` hands to
## `Services.bank_run`.
static func gain(def: QuestDef, summary: Dictionary) -> int:
	if int(summary.get("tier", 0)) < def.min_tier:
		return 0
	match def.kind:
		QuestDef.Kind.PLAY_RUNS:
			return 1
		QuestDef.Kind.WIN_RUNS:
			return 1 if bool(summary.get("won", false)) else 0
		QuestDef.Kind.CLEAR_WAVES:
			return maxi(0, int(summary.get("waves_cleared", 0)))
		QuestDef.Kind.KILL_BOSS:
			return 1 if bool(summary.get("boss_died", false)) else 0
		QuestDef.Kind.KILL_ENEMIES:
			return maxi(0, int(summary.get("kills", 0)))
	return 0


## Add a finished run to today's quests. Progress stops at the target.
static func apply_run(profile: Profile, reg: DataRegistry, summary: Dictionary) -> void:
	for id in profile.quest_ids:
		var def := reg.quests.get(id) as QuestDef
		if def == null:
			continue
		var now: int = int(profile.quest_progress.get(String(id), 0))
		profile.quest_progress[String(id)] = mini(def.target, now + gain(def, summary))
	profile.pristine = false


static func progress_of(profile: Profile, id: StringName) -> int:
	return int(profile.quest_progress.get(String(id), 0))


static func is_done(profile: Profile, def: QuestDef) -> bool:
	return progress_of(profile, def.id) >= def.target


static func is_claimed(profile: Profile, id: StringName) -> bool:
	return profile.quest_claimed.has(String(id))


## Why `id` cannot be claimed, as a translation key, or "" when it can.
static func check_claim(profile: Profile, reg: DataRegistry, id: StringName) -> String:
	var def := reg.quests.get(id) as QuestDef
	if def == null or not profile.quest_ids.has(id):
		return "quest.err.unknown"
	if is_claimed(profile, id):
		return "quest.claimed"
	if not is_done(profile, def):
		return "quest.err.unfinished"
	return ""
