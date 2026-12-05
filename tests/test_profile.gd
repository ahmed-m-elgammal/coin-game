extends SceneTree
## Proves slice 1 of the meta layer (docs/META.md 7): the reward rule matches the bible's table,
## a profile round-trips through the file, a write is atomic, a newer or damaged save is never
## trusted or overwritten, a run banks once, and a loss pays a bonus once.
##
##   godot --headless --path . --script tests/test_profile.gd
##
## Exit: 0 pass, 1 failure.

const FILE := "user://profile_test.json"

var failures := 0
var checks := 0
var bal: Balance = null


func _initialize() -> void:
	bal = load("res://data/balance.tres") as Balance
	_clean()
	_check_rewards()
	_check_split()
	_check_round_trip()
	_check_newer_and_bad()
	_check_banking()
	_check_atomic()
	_clean()
	print("test_profile: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _path(suffix: String = "") -> String:
	return ProjectSettings.globalize_path(FILE + suffix)


func _clean() -> void:
	for suffix in ["", ".tmp"]:
		DirAccess.remove_absolute(_path(suffix))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://profile_test.json.bad"))


# the bible's table (5, section 101-111): tier 0 first clear 260 gold, repeat 220, tier 10 repeat 436
func _check_rewards() -> void:
	_check(Rewards.gold(bal, 20, true, 0, true, false) == 260, "tier 0 first clear pays 260 gold")
	_check(Rewards.gold(bal, 20, true, 0, false, false) == 220, "tier 0 repeat pays 220 gold")
	_check(Rewards.gold(bal, 20, true, 10, false, false) == 436, "tier 10 repeat pays 436 gold")
	_check(Rewards.copies(bal, 20, true) == 25, "a full clear pays 25 copies")
	_check(Rewards.copies(bal, 0, false) == bal.copies_base, "an empty run still pays the copy floor")
	_check(Rewards.gold(bal, 0, false, 0, false, false) == 0, "wave 0 pays no gold")
	_check(Rewards.gold(bal, 8, false, 0, false, true) == int(round(64.0 * bal.loss_gold_bonus)), "the loss bonus multiplies the next run's gold")


func _check_split() -> void:
	var deck: Array = [&"a", &"b", &"c"]
	var owned: Array = [&"a", &"b", &"c", &"d", &"e"]
	var split := Rewards.split_copies(bal, 25, deck, owned, 7)
	var sum := 0
	for id in split:
		sum += int(split[id])
	_check(sum == 25, "the split hands out every copy (got %d)" % sum)
	_check(Rewards.split_copies(bal, 25, deck, owned, 7) == split, "one seed always splits the same way")
	var deck_sum := 0
	for id in deck:
		deck_sum += int(split.get(id, 0))
	_check(deck_sum >= 15, "the deck gets at least its share (got %d of 25)" % deck_sum)
	_check(Rewards.split_copies(bal, 10, deck, [], 1).size() > 0, "nothing owned: the copies go to the deck, not away")
	_check(Rewards.split_copies(bal, 0, deck, owned, 1).is_empty(), "no copies, no split")


func _filled() -> Profile:
	var p := Profile.new()
	p.gold = 123
	p.copies = {"sharpArrows": 5}
	p.levels = {"sharpArrows": 3}
	p.deck = [&"sharpArrows"]
	p.hero = &"rogue"
	p.cleared_tier = 2
	p.loss_bonus = true
	p.banked = ["k1"]
	p.pristine = false
	return p


func _check_round_trip() -> void:
	_check(ProfileStore.write(_filled(), FILE), "the profile file writes")
	var loaded := ProfileStore.load_from(FILE)
	_check(loaded.status == ProfileStore.Status.OK, "a written profile loads as OK")
	var p := loaded.profile
	_check(p.gold == 123 and p.level_of(&"sharpArrows") == 3 and p.copies_of(&"sharpArrows") == 5, "gold, level and copies survive a restart")
	_check(p.deck == [&"sharpArrows"] and p.hero == &"rogue" and p.cleared_tier == 2 and p.loss_bonus and p.banked == ["k1"], "deck, hero, cleared tier, loss bonus and banked keys survive")
	_check(p.level_of(&"missing") == 1 and p.copies_of(&"missing") == 0, "an unknown id is level 1 with no copies")
	_clean()
	var empty := ProfileStore.load_from(FILE)
	_check(empty.status == ProfileStore.Status.EMPTY and empty.profile.gold == 0 and empty.profile.pristine, "no file is an empty first-run profile")
	_check(empty.profile.cleared_tier == -1 and empty.profile.deck.is_empty(), "the empty profile has nothing cleared and no deck yet")


func _check_newer_and_bad() -> void:
	var newer := _filled().to_dict()
	newer["schema_version"] = DataSchema.SCHEMA_VERSION + 1
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(newer))
	f.close()
	var before := FileAccess.get_file_as_string(FILE)
	var loaded := ProfileStore.load_from(FILE)
	_check(loaded.status == ProfileStore.Status.NEWER, "a newer save is reported as newer")
	_check(not loaded.writable and loaded.profile.pristine, "a newer save plays on a temporary profile that may not be written")
	_check(FileAccess.get_file_as_string(FILE) == before, "a newer save is left untouched")
	_clean()
	var g := FileAccess.open(FILE, FileAccess.WRITE)
	g.store_string("{ not json")
	g.close()
	var bad := ProfileStore.load_from(FILE)
	_check(bad.status == ProfileStore.Status.BAD and bad.profile.pristine, "a damaged save is reported and replaced by an empty profile")
	_check(FileAccess.file_exists(FILE + ".bad") and not FileAccess.file_exists(FILE), "a damaged save is set aside, not deleted")
	_clean()


func _check_banking() -> void:
	var p := Profile.new()
	var split := {"a": 3, "b": 2}
	var one := p.bank("run:1", 100, split, false, 0, false, false)
	_check(p.gold == 100 and p.copies_of(&"a") == 3 and one.copies_total == 5, "banking pays gold and copies")
	_check(p.loss_bonus and p.cleared_tier == -1, "a loss arms the bonus and clears nothing")
	var again := p.bank("run:1", 100, split, false, 0, false, false)
	_check(again.already_banked and p.gold == 100 and p.copies_of(&"a") == 3, "the same run key never pays twice")
	var win := p.bank("run:2", 200, split, true, 0, true, true)
	_check(win.first_clear and win.bonus_applied and not p.loss_bonus and p.cleared_tier == 0, "a win after a loss spends the bonus and clears the tier")
	var lower := p.bank("run:3", 0, {}, true, 0, false, false)
	_check(p.cleared_tier == 0 and not lower.first_clear, "a repeat clear does not move the cleared tier")
	for i in range(Profile.BANKED_KEEP + 5):
		p.bank("fill:%d" % i, 0, {}, true, 0, false, false)
	_check(p.banked.size() == Profile.BANKED_KEEP, "the banked list stays bounded")


func _check_atomic() -> void:
	# a stale temp file from a killed write must not be read, and must not block the next write
	var t := FileAccess.open(FILE + ".tmp", FileAccess.WRITE)
	t.store_string("half a file")
	t.close()
	_check(ProfileStore.load_from(FILE).status == ProfileStore.Status.EMPTY, "a half-written temp file is not a profile")
	_check(ProfileStore.write(_filled(), FILE), "a write succeeds over a stale temp file")
	_check(not FileAccess.file_exists(FILE + ".tmp") and ProfileStore.load_from(FILE).profile.gold == 123, "the temp file is gone and the real file is whole")
	var p2 := _filled()
	p2.gold = 999
	_check(ProfileStore.write(p2, FILE) and ProfileStore.load_from(FILE).profile.gold == 999, "a second write replaces the first")
