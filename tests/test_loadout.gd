extends SceneTree
## Proves slice 3 of the meta layer (docs/META.md 7): the unlock rule, deck and hero legality
## with a reason for every refusal, a saved loadout reaching the next run, a stale saved deck
## falling back to the starting one, and the end-of-run read carrying what a clear opened.
##
##   godot --headless --path . --script tests/test_loadout.gd
##
## Exit: 0 pass, 1 failure.

var failures := 0
var checks := 0
var phase := 0
var reg: DataRegistry = null


func _initialize() -> void:
	reg = Sim.catalog()
	_check_unlock_rule()
	_check_deck_rules()
	_check_hero_rules()


func _process(_delta: float) -> bool:
	phase += 1
	if phase < 2:
		return false
	# the autoloads have run `_ready` by now
	_check_services_and_game()
	print("test_loadout: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _ids_with_tier(table: Dictionary, tier: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for key in table:
		if table[key].unlock_tier == tier:
			out.append(StringName(key))
	out.sort()
	return out


func _check_unlock_rule() -> void:
	_check(Loadout.is_unlocked(-1, -1), "the starting set is open on an empty profile")
	_check(Loadout.is_unlocked(0, -1), "tier 0 content is open from the first run")
	_check(not Loadout.is_unlocked(1, -1), "tier 1 content is closed before a clear")
	_check(Loadout.is_unlocked(1, 0), "clearing tier 0 opens tier 1 content")
	_check(not Loadout.is_unlocked(2, 0), "clearing tier 0 does not open tier 2 content")
	_check(Loadout.tier_to_clear(3) == 2 and Loadout.tier_to_clear(0) == -1 and Loadout.tier_to_clear(-1) == -1, "the tier to clear for a locked row")
	var none := Loadout.owned_ids(reg, -1)
	var one := Loadout.owned_ids(reg, 0)
	_check(none.size() > 0 and one.size() > none.size(), "a first clear opens more than the empty profile has")
	_check(one.has(&"tinker") and not none.has(&"tinker"), "the Tinker opens with the first clear")
	_check(none.has(&"rogue"), "the Rogue is there from the start")


func _starter() -> Array:
	return Array(Cards.starter_deck(reg.cards))


func _check_deck_rules() -> void:
	var size: int = reg.balance.deck_size
	var deck := _starter()
	_check(deck.size() == size, "the starting deck is exactly deck_size cards (%d vs %d)" % [deck.size(), size])
	_check(Loadout.check_deck(deck, reg, -1).is_empty(), "the starting deck is legal on an empty profile")
	var short := deck.duplicate()
	short.pop_back()
	_check(_keys(Loadout.check_deck(short, reg, -1)).has(Loadout.REASON_SIZE), "a short deck is refused for its size")
	var dup := deck.duplicate()
	dup[1] = dup[0]
	_check(_keys(Loadout.check_deck(dup, reg, -1)).has(Loadout.REASON_DUPLICATE), "a repeated card is refused")
	var ghost := deck.duplicate()
	ghost[0] = &"noSuchCard"
	_check(_keys(Loadout.check_deck(ghost, reg, -1)).has(Loadout.REASON_UNKNOWN), "an unknown card is refused")
	var locked: Array[StringName] = _ids_with_tier(reg.cards, 1)
	_check(not locked.is_empty(), "the data has tier 1 cards to test with")
	var with_locked := deck.duplicate()
	with_locked[0] = locked[0]
	var why := Loadout.check_deck(with_locked, reg, -1)
	_check(_keys(why).has(Loadout.REASON_LOCKED) and int(why[0]["n"]) == 0 and why[0]["id"] == locked[0], "a locked card is refused and names the tier to clear")
	_check(Loadout.check_deck(with_locked, reg, 0).is_empty(), "the same deck is legal after the first clear")


func _check_hero_rules() -> void:
	_check(Loadout.check_hero(&"rogue", reg, -1).is_empty(), "the Rogue can always be picked")
	var why := Loadout.check_hero(&"tinker", reg, -1)
	_check(_keys(why).has(Loadout.REASON_HERO_LOCKED), "a locked hero is refused")
	_check(Loadout.check_hero(&"tinker", reg, 0).is_empty(), "the Tinker can be picked after the first clear")
	_check(_keys(Loadout.check_hero(&"nobody", reg, 10)).has(Loadout.REASON_HERO_UNKNOWN), "an unknown hero is refused")


func _keys(reasons: Array[Dictionary]) -> Array:
	var out: Array = []
	for r in reasons:
		out.append(r["key"])
	return out


func _check_services_and_game() -> void:
	var services: Node = get_root().get_node("Services")
	var game: Node = get_root().get_node("Game")
	var path := "user://profile_loadout_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(path)
	_check(services.profile.pristine, "a fresh path is a first run")
	var base: Dictionary = services.loadout()
	_check(base["deck"].is_empty() and base["hero"] == &"", "an empty profile has no saved loadout, so a run uses the starting one")
	_check(not services.set_hero(&"tinker").is_empty() and services.profile.hero == &"", "a refused hero changes nothing")
	var swapped := _starter()
	swapped[0] = _ids_with_tier(reg.cards, 0)[0] if not _ids_with_tier(reg.cards, 0).is_empty() else swapped[0]
	_check(services.set_deck(swapped).is_empty() and services.profile.deck == swapped, "a legal deck is saved")
	var bad := swapped.duplicate()
	bad.pop_back()
	_check(not services.set_deck(bad).is_empty() and services.profile.deck == swapped, "an illegal deck is refused and the saved one stays")
	# it survives a restart, and reaches the run
	services.load_profile(path)
	_check(services.profile.deck == swapped, "the saved deck survives a restart")
	_check(game.start_run(&"threat", 0, 4242), "a run starts from the saved loadout")
	var picked: Array = game.state.deck
	picked.sort()
	var want := swapped.duplicate()
	want.sort()
	_check(picked == want, "a run that names no deck plays the saved deck")
	_check(game.start_run(&"threat", 0, 4243, _starter()) and game.state.deck.size() == _starter().size(), "a run that names its deck keeps it")
	# a deck made stale by a content change falls back
	services.profile.deck = [&"gone"]
	_check(services.loadout()["deck"].is_empty(), "a saved deck that is no longer legal falls back to the starting one")
	# the end-of-run read
	services.load_profile(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(path)
	game.start_run(&"threat", 0, 9001)
	var st: SimState = game.state
	st.over = true
	st.outcome = &"win"
	st.wave = st.waves_total
	st.stats.final_boss = true
	var payout: Profile.Payout = game._bank_run()
	_check(payout != null and payout.outcome == &"win" and payout.tier == 0 and payout.waves_cleared == st.waves_total, "the end read carries the run facts")
	_check(payout.gold > 0 and payout.gold_after == services.profile.gold and payout.cleared_tier_after == 0 and payout.tier_opened, "the end read carries the wallet after and the cleared tier")
	_check(payout.unlocked.has(&"tinker"), "the end read says the first clear opened the Tinker")
	var again: Profile.Payout = game._bank_run()
	_check(again.already_banked and again.unlocked.is_empty() and services.profile.gold == payout.gold_after, "reading the same run again pays and unlocks nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(ProfileStore.HEADLESS_PATH)
