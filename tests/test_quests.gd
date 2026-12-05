extends SceneTree
## Proves slice 6 of the meta layer (docs/META.md 7): a date picks the same quests every time,
## a finished run moves them by their kind and tier, a finished quest pays once, the state
## survives a restart, a new day rolls them, and an old save with no quest fields still loads.
##
##   godot --headless --path . --script tests/test_quests.gd
##
## Exit: 0 pass, 1 failure.

var failures := 0
var checks := 0
var phase := 0
var reg: DataRegistry = null


func _initialize() -> void:
	reg = Sim.catalog()
	_check_pick()
	_check_gain()
	_check_plural()


func _process(_delta: float) -> bool:
	phase += 1
	if phase < 2:
		return false
	_check_services()
	print("test_quests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _check_pick() -> void:
	var n: int = reg.balance.daily_quest_count
	_check(reg.quests.size() >= n, "the pool holds at least a day's quests")
	var a := Quests.pick(reg, "2026-12-05")
	_check(a.size() == n and a == Quests.pick(reg, "2026-12-05"), "a date picks the same quests every time")
	var distinct := {}
	for id in a:
		distinct[id] = true
		_check(reg.quests.has(id), "%s is in the pool" % id)
	_check(distinct.size() == a.size(), "a day never offers one quest twice")
	var seen := {}
	for d in range(1, 29):
		seen[str(Quests.pick(reg, "2027-01-%02d" % d))] = true
	_check(seen.size() > 3, "different days offer different sets")
	_check(Quests.pick(reg, "").is_empty(), "no date, no quests")


func _quest(kind: int) -> QuestDef:
	var ids := reg.ids("quests")
	for id in ids:
		var q: QuestDef = reg.quests[id]
		if q.kind == kind and q.min_tier == 0:
			return q
	return null


func _check_gain() -> void:
	var run := {"tier": 0, "won": false, "waves_cleared": 7, "boss_died": false, "kills": 120}
	var win := {"tier": 3, "won": true, "waves_cleared": 20, "boss_died": true, "kills": 400}
	_check(Quests.gain(_quest(QuestDef.Kind.PLAY_RUNS), run) == 1, "a finished run counts for a play quest")
	_check(Quests.gain(_quest(QuestDef.Kind.CLEAR_WAVES), run) == 7, "waves cleared add up")
	_check(Quests.gain(_quest(QuestDef.Kind.KILL_ENEMIES), run) == 120, "kills add up")
	_check(Quests.gain(_quest(QuestDef.Kind.KILL_BOSS), run) == 0, "no boss death, no boss progress")
	_check(Quests.gain(_quest(QuestDef.Kind.KILL_BOSS), win) == 1, "a boss death counts")
	var win_q: QuestDef = null
	var hard: QuestDef = null
	for id in reg.ids("quests"):
		var q: QuestDef = reg.quests[id]
		if q.kind == QuestDef.Kind.WIN_RUNS:
			if q.min_tier == 0:
				win_q = q
			else:
				hard = q
	_check(win_q != null and Quests.gain(win_q, run) == 0 and Quests.gain(win_q, win) == 1, "only a win counts for a win quest")
	if hard != null:
		var low := win.duplicate()
		low["tier"] = hard.min_tier - 1
		_check(Quests.gain(hard, low) == 0 and Quests.gain(hard, win) == 1, "a run below the quest's tier does not count")


func _check_services() -> void:
	var services: Node = get_root().get_node("Services")
	var path := "user://profile_quests_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(path)
	var profile: Profile = services.profile
	_check(profile.quest_ids.is_empty(), "a new profile has no quests rolled")
	var day := Time.get_date_string_from_system(false)
	var next_day := Time.get_date_string_from_unix_time(
		Time.get_unix_time_from_datetime_string(day + "T00:00:00") + 86400)
	_check(services.refresh_quests(day), "the first look rolls the day")
	_check(profile.quest_ids == Quests.pick(reg, day) and not services.refresh_quests(day), "the same day does not roll again")
	# one known quest, so the run's effect is exact
	var q := _quest(QuestDef.Kind.PLAY_RUNS)
	profile.quest_ids = [q.id]
	_check(services.claim_quest(q.id) == "quest.err.unfinished", "an unfinished quest is refused with its reason")
	_check(services.claim_quest(&"noSuchQuest") == "quest.err.unknown", "a quest that is not today's is refused")
	for i in q.target:
		services.bank_run({"run_key": "t:%d" % i, "won": false, "tier": 0, "waves_cleared": 2, "boss_died": false, "seed": i, "deck": [], "owned": [], "kills": 10})
	_check(Quests.progress_of(profile, q.id) == q.target and Quests.is_done(profile, q), "banked runs moved the quest to its target")
	services.bank_run({"run_key": "t:extra", "won": false, "tier": 0, "waves_cleared": 2, "boss_died": false, "seed": 9, "deck": [], "owned": [], "kills": 10})
	_check(Quests.progress_of(profile, q.id) == q.target, "progress stops at the target")
	var gold_before := profile.gold
	var copies_before := 0
	for k in profile.copies:
		copies_before += int(profile.copies[k])
	_check(services.claim_quest(q.id) == "", "a finished quest is claimed")
	var copies_after := 0
	for k in profile.copies:
		copies_after += int(profile.copies[k])
	_check(profile.gold == gold_before + q.gold and copies_after == copies_before + q.copies, "it paid its gold and its copies")
	_check(services.claim_quest(q.id) == "quest.claimed" and profile.gold == gold_before + q.gold, "a second claim pays nothing")
	var saved_gold := profile.gold
	services.load_profile(path)
	_check(services.profile.quest_day == day and Quests.is_claimed(services.profile, q.id) and services.profile.gold == saved_gold, "the day, the claim and the wallet survive a restart")
	_check(services.refresh_quests(next_day) and services.profile.quest_claimed.is_empty() and services.profile.quest_progress.is_empty(), "a new day rolls fresh quests")
	# an older save has none of the quest fields
	var old := Profile.from_dict({"gold": 5})
	_check(old.quest_day == "" and old.quest_ids.is_empty() and old.gold == 5, "a save from before quests loads with none")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(ProfileStore.HEADLESS_PATH)


func _check_plural() -> void:
	var one := Loc.plural("meta.upgrade.price", 1, {"gold": "10"})
	var many := Loc.plural("meta.upgrade.price", 2, {"gold": "10", "copies": "2"})
	_check(one == "10 gold and 1 copy" and many == "10 gold and 2 copies", "one copy reads as a copy, two as copies")
	_check(Loc.plural("leveling.copies", 1, {"n": "1"}) != "leveling.copies.one", "every singular key resolves")
