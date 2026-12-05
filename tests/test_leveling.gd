extends SceneTree
## Proves slice 2 of the meta layer (docs/META.md 3): the level ladder costs what the bible says
## (1,820 gold to level 7; 92, 53 and 30 copies for a common, a rare and an epic), a level is
## refused with a reason and takes nothing when the wallet is short, a paid level is saved and
## survives a restart, and a levelled loadout reaches the next run and changes it.
##
##   godot --headless --path . --script tests/test_leveling.gd
##
## Exit: 0 pass, 1 failure.

var failures := 0
var checks := 0
var phase := 0
var reg: DataRegistry = null


func _initialize() -> void:
	reg = Sim.catalog()
	_check_costs()


func _process(_delta: float) -> bool:
	phase += 1
	if phase < 2:
		return false
	_check_wallet_and_run()
	print("test_leveling: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _first_card(rarity: int, open_only: bool = false) -> CardDef:
	var ids: Array = reg.cards.keys()
	ids.sort()
	for id in ids:
		var c := reg.cards[id] as CardDef
		if int(c.rarity) == rarity and (not open_only or c.unlock_tier <= 0):
			return c
	return null


func _totals(def: Resource) -> Dictionary:
	var gold := 0
	var copies := 0
	for level in range(1, reg.balance.level_max):
		var price := Leveling.cost(reg.balance, def, level)
		gold += int(price["gold"])
		copies += int(price["copies"])
	return {"gold": gold, "copies": copies}


func _check_costs() -> void:
	var bal := reg.balance
	var common := _first_card(CardDef.Rarity.COMMON)
	var rare := _first_card(CardDef.Rarity.RARE)
	var epic := _first_card(CardDef.Rarity.EPIC)
	_check(common != null and rare != null and epic != null, "the data has a card of each rarity to test with")
	var hero := reg.heroes[&"rogue"] as HeroDef
	_check(_totals(common)["gold"] == 1820 and _totals(common)["copies"] == 92, "a common card costs 1,820 gold and 92 copies to level 7")
	_check(_totals(rare)["gold"] == 1820 and _totals(rare)["copies"] == 53, "a rare card costs 1,820 gold and 53 copies to level 7")
	_check(_totals(epic)["gold"] == 1820 and _totals(epic)["copies"] == 30, "an epic card costs 1,820 gold and 30 copies to level 7")
	_check(_totals(hero)["copies"] == 53, "a hero pays the rare column")
	_check(Leveling.cost(bal, common, bal.level_max).is_empty() and Leveling.cost(bal, common, 0).is_empty(), "there is no price above the top level or below level 1")
	_check(int(Leveling.cost(bal, common, 1)["gold"]) == 10 and int(Leveling.cost(bal, common, 1)["copies"]) == 2, "level 1 to 2 is 10 gold and 2 common copies")


func _keys(reasons: Array) -> Array:
	var out: Array = []
	for r in reasons:
		out.append(r["key"])
	return out


func _check_wallet_and_run() -> void:
	var services: Node = get_root().get_node("Services")
	var game: Node = get_root().get_node("Game")
	var path := "user://profile_leveling_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(path)
	var card := _first_card(CardDef.Rarity.COMMON, true)
	var id: StringName = card.id
	var why: Array = services.level_up(id)
	_check(_keys(why).has(Leveling.REASON_GOLD) and _keys(why).has(Leveling.REASON_COPIES), "an empty wallet is refused for both gold and copies")
	_check(int(why[0]["n"]) == 10 and int(why[1]["n"]) == 2, "the refusal says how much is missing")
	_check(services.profile.level_of(id) == 1 and services.profile.gold == 0, "a refusal takes nothing and changes nothing")
	_check(_keys(services.level_up(&"noSuchCard")).has(Leveling.REASON_UNKNOWN), "an unknown id is refused")
	var locked: StringName = &""
	for key in reg.cards:
		if reg.cards[key].unlock_tier > 0:
			locked = key
			break
	_check(_keys(services.level_up(locked)).has(Leveling.REASON_LOCKED), "a card the player has not unlocked cannot be levelled")
	services.profile.gold = 15
	services.profile.copies[String(id)] = 1
	_check(_keys(services.level_up(id)) == [Leveling.REASON_COPIES], "enough gold but not enough copies is refused for copies only")
	services.profile.copies[String(id)] = 5
	services.profile.pristine = false
	_check(services.level_up(id).is_empty(), "a paid level goes through")
	_check(services.profile.level_of(id) == 2 and services.profile.gold == 5 and services.profile.copies_of(id) == 3, "it took 10 gold and 2 copies and raised the level")
	services.load_profile(path)
	_check(services.profile.level_of(id) == 2 and services.profile.gold == 5, "the level and the wallet survive a restart")
	# to the top, with the price of every step
	services.profile.gold = 100000
	services.profile.copies[String(id)] = 1000
	var steps := 0
	while services.level_up(id).is_empty():
		steps += 1
	_check(services.profile.level_of(id) == reg.balance.level_max and steps == reg.balance.level_max - 2, "it climbs to the top level and stops")
	_check(_keys(services.level_up(id)) == [Leveling.REASON_MAX], "the top level is refused as the top level")
	# a levelled loadout reaches the run and changes it
	var deck: Array = Array(Cards.starter_deck(reg.cards))
	services.profile.deck = deck.duplicate()
	for card_id in deck:
		services.profile.levels[String(card_id)] = reg.balance.level_max
	services.profile.pristine = false
	game.start_run(&"threat", 0, 77)
	var levelled: SimState = game.state
	_check(levelled.card_levels.get(deck[0], 1) == reg.balance.level_max and levelled.pi > 1.0, "a run that names no loadout plays the saved levels, and its power index shows it")
	services.profile.levels.clear()
	game.start_run(&"threat", 0, 77)
	var plain: SimState = game.state
	_check(plain.pi == 1.0 and plain.m_t < levelled.m_t, "the same seed at level 1 has an index of 1 and softer enemies")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	services.load_profile(ProfileStore.HEADLESS_PATH)
