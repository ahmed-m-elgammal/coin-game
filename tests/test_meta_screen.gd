extends SceneTree
## Proves slice 5 of the meta layer (docs/META.md 5, 6): the Collection, Upgrade and Heroes
## tiles are live and open one screen in three modes; every row reads the profile; a press goes
## through `Services` and a refusal shows its reason; an empty profile shows the first-run state;
## a newer save shows its notice and never writes; Ranking, Shop, Events-style tiles stay locked.
##
##   godot --headless --path . --script tests/test_meta_screen.gd
##
## Exit: 0 pass, 1 failure.

const WORLD := preload("res://scenes/world.tscn")
const PATH := "user://profile_meta_screen_test.json"

var failures := 0
var checks := 0
var phase := 0
var world: Node = null
var services: Node = null


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	world = WORLD.instantiate()
	world.autostart = false
	world.autopilot = false
	get_root().add_child(world)
	world.set_process(false)
	world.set_physics_process(false)


func _process(_delta: float) -> bool:
	phase += 1
	if phase < 3:
		return false
	services = get_root().get_node("Services")
	services.load_profile(PATH)
	_run()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	services.load_profile(ProfileStore.HEADLESS_PATH)
	print("test_meta_screen: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


func _labels(root: Node) -> Array:
	var out: Array = []
	for node in root.find_children("*", "Label", true, false):
		out.append((node as Label).text)
	return out


func _has_label(root: Node, text: String) -> bool:
	return _labels(root).has(text)


func _run() -> void:
	var meta := _find(world, "Meta") as MetaScreen
	var title := _find(world, "Title")
	_check(meta != null, "the world has a Meta screen")
	if meta == null:
		return
	# the tiles
	for tile_name in ["Collection", "Upgrade", "Heroes", "Daily"]:
		var tile := _find(world, tile_name) as MenuTile
		_check(tile != null and not tile.locked and not tile.disabled, "the %s tile is live" % tile_name)
	for tile_name in ["Shop", "Rewards", "Achievements"]:
		var tile := _find(world, tile_name) as MenuTile
		_check(tile != null and tile.locked and tile.disabled, "the %s tile is still locked: no system behind it yet" % tile_name)
	var reg: DataRegistry = Sim.catalog()

	# first run: an empty profile
	_check(services.profile.pristine and services.profile_status == ProfileStore.Status.EMPTY, "the test starts from an empty profile")
	meta.show_mode(MetaScreen.Mode.COLLECTION)
	_check(meta.visible and UiState.modal_open, "opening a mode shows the screen over the board")
	_check(_has_label(meta, Loc.key("meta.wallet", {"n": Loc.num(0)})), "an empty wallet reads 0 gold")
	_check(_has_label(meta, Loc.key("meta.deck.count", {"n": reg.balance.deck_size, "size": reg.balance.deck_size})), "an empty profile shows the starting deck, full")
	var locked_card := ""
	for id in reg.cards:
		if reg.cards[id].unlock_tier > 0:
			locked_card = String(id)
			break
	var locked_row := _find(meta, "Row_%s" % locked_card)
	_check(locked_row != null and _find(meta, "Toggle_%s" % locked_card) == null, "a locked card has a row and no Add button")
	_check(locked_row != null and _has_label(locked_row, Loc.key("meta.locked", {"n": Loadout.tier_to_clear(reg.cards[StringName(locked_card)].unlock_tier)})), "a locked card says which threat opens it")
	var starter: Array = Array(Cards.starter_deck(reg.cards))
	# remove one, then save: the deck is short, the reason shows, nothing is saved
	var out_id: StringName = starter[0]
	(_find(meta, "Toggle_%s" % out_id) as Button).pressed.emit()
	_check(_has_label(meta, Loc.key("meta.deck.count", {"n": reg.balance.deck_size - 1, "size": reg.balance.deck_size})), "removing a card moves the deck count")
	(_find(meta, "SaveDeck") as Button).pressed.emit()
	_check(_has_label(meta, Loc.key(Loadout.REASON_SIZE, {"n": reg.balance.deck_size})), "an illegal deck shows its reason")
	_check(services.profile.deck.is_empty(), "an illegal deck was not saved")
	# put it back and save
	(_find(meta, "Toggle_%s" % out_id) as Button).pressed.emit()
	(_find(meta, "SaveDeck") as Button).pressed.emit()
	_check(services.profile.deck.size() == reg.balance.deck_size, "a legal deck is saved from the screen")
	_check(_find(meta, "DeckUnsaved") == null, "a saved deck is not marked unsaved")

	# a full deck does not take a thirteenth card, and says so before the press
	var extra := &""
	for id in reg.cards:
		if Loadout.is_unlocked(reg.cards[id].unlock_tier, services.profile.cleared_tier) and not starter.has(id):
			extra = id
			break
	if extra != &"":
		var add_btn := _find(meta, "Toggle_%s" % extra) as Button
		_check(add_btn != null and add_btn.disabled, "a full deck leaves Add off")
		_check(_has_label(meta, Loc.key("meta.deck.full")), "a full deck says it is full")
		(_find(meta, "Toggle_%s" % out_id) as Button).pressed.emit()
		var add_btn2 := _find(meta, "Toggle_%s" % extra) as Button
		_check(add_btn2 != null and not add_btn2.disabled, "room in the deck turns Add back on")
	# an edited deck is marked, and the first Back warns instead of dropping it
	_check(_find(meta, "DeckUnsaved") != null, "an edited deck is marked unsaved")
	(_find(meta, "Back") as Button).pressed.emit()
	_check(meta.visible and _has_label(meta, Loc.key("meta.deck.leave")), "the first Back warns before the draft is dropped")
	(_find(meta, "Back") as Button).pressed.emit()
	_check(not meta.visible, "the second Back leaves")

	# upgrade: an empty wallet cannot level, and says why
	meta.show_mode(MetaScreen.Mode.UPGRADE)
	var card_id: StringName = starter[0]
	var go := _find(meta, "Level_%s" % card_id) as Button
	_check(go != null and go.disabled, "with nothing in the wallet the level button is off")
	var gold_text := Loc.key("leveling.gold", {"n": Loc.num(10)})
	var says_gold := false
	for l in _labels(meta):
		if String(l).begins_with(gold_text):
			says_gold = true
	_check(says_gold, "the row says how much gold is missing")
	_check(go.theme_type_variation == &"BtnLocked", "a level that cannot be bought is not an orange button")
	services.profile.gold = 100
	services.profile.copies[String(card_id)] = 10
	services.profile.pristine = false
	meta.refresh()
	go = _find(meta, "Level_%s" % card_id) as Button
	_check(go != null and not go.disabled, "with the price in the wallet the level button is on")
	# the affordable row is listed before every row that is not
	var seen_blocked := false
	var order_ok := true
	for btn in meta.find_children("Level_*", "Button", true, false):
		if (btn as Button).disabled:
			seen_blocked = true
		elif seen_blocked:
			order_ok = false
	_check(order_ok, "what can be bought is listed before what cannot")
	go.pressed.emit()
	_check(services.profile.level_of(card_id) == 2 and services.profile.gold == 90, "pressing it pays and levels, through Services")
	_check(_has_label(meta, Loc.key("meta.wallet", {"n": Loc.num(90)})), "the wallet on the screen follows the payment")

	# heroes: locked heroes cannot be picked
	meta.show_mode(MetaScreen.Mode.HEROES)
	_check(_find(meta, "Pick_rogue") != null and (_find(meta, "Pick_rogue") as Button).disabled, "the Rogue shows as picked")
	_check(_find(meta, "Pick_tinker") == null, "a locked hero has no Pick button")
	services.profile.cleared_tier = 0
	meta.refresh()
	var pick := _find(meta, "Pick_tinker") as Button
	_check(pick != null and not pick.disabled, "after the first clear the Tinker can be picked")
	pick.pressed.emit()
	_check(services.profile.hero == &"tinker", "picking a hero saves it")

	# bestiary: one row per enemy def, locked rows stay
	meta.show_mode(MetaScreen.Mode.BESTIARY)
	var rows := 0
	for eid in reg.enemies:
		if _find(meta, "Enemy_%s" % eid) != null:
			rows += 1
	_check(rows == reg.enemies.size() and rows > 0, "the bestiary has a row for every enemy def")

	# quests: the day's three, a finished one can be claimed from the screen, once
	meta.show_mode(MetaScreen.Mode.QUESTS)
	_check(services.profile.quest_ids.size() == reg.balance.daily_quest_count, "opening the quests rolls the day's quests")
	for qid in services.profile.quest_ids:
		_check(_find(meta, "Claim_%s" % qid) != null and (_find(meta, "Claim_%s" % qid) as Button).disabled, "an unfinished quest's Claim is off")
	var done_id: StringName = services.profile.quest_ids[0]
	services.profile.quest_progress[String(done_id)] = (reg.quests[done_id] as QuestDef).target
	meta.refresh()
	var claim := _find(meta, "Claim_%s" % done_id) as Button
	_check(claim != null and not claim.disabled, "a finished quest's Claim is on")
	var gold_q: int = services.profile.gold
	claim.pressed.emit()
	_check(services.profile.gold == gold_q + (reg.quests[done_id] as QuestDef).gold, "pressing Claim pays, through Services")
	_check((_find(meta, "Claim_%s" % done_id) as Button).disabled, "a claimed quest cannot be claimed again")

	# a newer save: the notice, and nothing is written
	services.profile_status = ProfileStore.Status.NEWER
	services.profile_writable = false
	meta.refresh()
	_check(_has_label(meta, Loc.key("meta.save.newer")), "a newer save says progress will not be kept")
	var before := FileAccess.get_file_as_string(PATH)
	services.profile.gold += 1
	_check(not services.save_profile() and FileAccess.get_file_as_string(PATH) == before, "a newer save is never written")
	services.profile_status = ProfileStore.Status.OK
	services.profile_writable = true

	# back returns to the title
	if title != null and title.has_method("hide_screen"):
		title.hide_screen()
	var closed := [false]
	meta.closed.connect(func() -> void: closed[0] = true)
	(_find(meta, "Back") as Button).pressed.emit()
	_check(closed[0] and not meta.visible and not UiState.modal_open, "Back closes the screen and gives the board back")
