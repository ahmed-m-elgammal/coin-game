class_name MetaScreen
extends Control
## The between-run screens (docs/META.md 5): Collection (the deck), Upgrade (level up) and Heroes
## (pick). One panel, one list, three modes, so the three lobby tiles open the same code.
##
## The screen holds no progress of its own. Every row reads `Services.profile` and `Loadout` /
## `Leveling`, and every press goes through `Services.set_deck`, `set_hero` or `level_up`, which
## say no with a reason the screen shows. Nothing here is a number a player can feel: the prices,
## the deck size and the levels all come from data.

enum Mode { COLLECTION, UPGRADE, HEROES, QUESTS, BESTIARY }

## The player closed the screen, so whoever opened it can come back.
signal closed

var mode: int = Mode.COLLECTION

var _title: Label = null
var _wallet: Label = null
var _title_box: VBoxContainer = null
var _header: HBoxContainer = null
var _notice: Label = null
var _list: VBoxContainer = null
var _scroll_wrap: Control = null
var _footer: VBoxContainer = null
var _panel: PanelContainer = null
var _scrim: ColorRect = null
var _center: MarginContainer = null
var _column: VBoxContainer = null
## The deck being edited in the collection, saved with the Save button.
var _draft: Array = []
var _draft_reason: String = ""
## The deck as it was when the screen opened, so an edited draft can be marked and not lost.
var _basis: Array = []
## The first Back on an edited deck only warns; the second one leaves.
var _leave_armed: bool = false
## Set by a save, cleared by the next edit: the "Deck saved" line under the list.
var _saved_tick: bool = false

const MARGIN := 12
const PANEL_MAX_WIDTH := 760.0
const ICON_PX := 40
const ROW_GAP := 8
const BTN_W := 84.0
const TITLE_KEYS := ["meta.collection.title", "meta.upgrade.title", "meta.heroes.title", "quest.title", "meta.bestiary.title"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	var services := get_node_or_null("/root/Services")
	if services != null and services.has_signal("profile_changed"):
		services.profile_changed.connect(_on_profile_changed)
	visible = false


func show_mode(which: int) -> void:
	mode = which
	if mode == Mode.QUESTS:
		# opening the screen is what starts a new day's quests
		var services := get_node_or_null("/root/Services")
		if services != null:
			services.refresh_quests()
	_draft = _starting_draft()
	_basis = _draft.duplicate()
	_draft_reason = ""
	_leave_armed = false
	_saved_tick = false
	visible = true
	UiState.modal_open = true
	refresh()


func hide_screen() -> void:
	visible = false
	UiState.modal_open = false


func is_shown() -> bool:
	return visible


# --- build ------------------------------------------------------------------------------

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.07, 0.05, 0.86)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self, backdrop, false)
	_scrim = backdrop
	resized.connect(_fit_scrim)

	var center := MarginContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		center.add_theme_constant_override("margin_" + side, MARGIN)
	UiKit.full_rect(self, center, false)
	_center = center

	_panel = UiKit.panel(UiKit.INK, 22)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box != null:
		box.border_color = UiKit.GOLD
		box.set_border_width_all(3)
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.custom_minimum_size.x = 0.0
	center.add_child(_panel)

	var column := UiKit.vbox(10)
	_column = column
	_panel.add_child(column)

	var header := UiKit.hbox(12)
	column.add_child(header)
	_header = header
	_title_box = UiKit.vbox(0)
	_title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_box)
	_title = UiKit.key_label(TITLE_KEYS[0], UiKit.SIZE_HEAD, UiKit.GOLD)
	_title.clip_text = true
	_title.custom_minimum_size.x = 0.0
	_title_box.add_child(_title)
	_wallet = UiKit.label("", UiKit.SIZE_SMALL, UiKit.GOLD)
	_wallet.name = "Wallet"
	_title_box.add_child(_wallet)
	var back := UiKit.button("meta.back", true, UiKit.SIZE_BODY)
	back.name = "Back"
	back.custom_minimum_size = Vector2(_btn_w(), 48.0)
	back.pressed.connect(_on_back)
	header.add_child(back)

	_notice = UiKit.label("", UiKit.SIZE_SMALL, UiKit.BLOOD)
	_notice.name = "Notice"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_notice)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# the list lives in a plain Control so its bottom edge can carry a fade: a row clipped by
	# the scroll otherwise ends in a button cut through the middle, right above the footer
	_scroll_wrap = Control.new()
	_scroll_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_scroll_wrap)
	_scroll_wrap.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := Gradient.new()
	fade.set_color(0, Color(UiKit.INK.r, UiKit.INK.g, UiKit.INK.b, 0.0))
	fade.set_color(1, Color(UiKit.INK.r, UiKit.INK.g, UiKit.INK.b, 1.0))
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	var edge := TextureRect.new()
	edge.name = "ListFade"
	edge.texture = tex
	edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.anchor_left = 0.0
	edge.anchor_top = 1.0
	edge.anchor_right = 1.0
	edge.anchor_bottom = 1.0
	edge.offset_top = -22.0
	_scroll_wrap.add_child(edge)
	_list = UiKit.vbox(ROW_GAP)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	_footer = UiKit.vbox(6)
	column.add_child(_footer)


# --- showing ----------------------------------------------------------------------------

## Redraw from the profile. Called when the screen opens and whenever the profile changes.
func refresh() -> void:
	var services := get_node_or_null("/root/Services")
	var reg: DataRegistry = Sim.catalog()
	if services == null or reg == null or services.profile == null:
		return
	var profile: Profile = services.profile
	_title.text = Loc.key(TITLE_KEYS[clampi(mode, 0, TITLE_KEYS.size() - 1)])
	_wallet.text = Loc.key("meta.wallet", {"n": Loc.num(profile.gold)})
	_notice.text = _notice_text(services.profile_status)
	_notice.visible = _notice.text != ""
	# taken out of the tree at once, so a redraw never leaves the old row beside the new one
	for box in [_list, _footer]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_place_wallet()
	_fit_scrim()
	match mode:
		Mode.COLLECTION:
			_fill_collection(profile, reg)
		Mode.UPGRADE:
			_fill_upgrade(profile, reg)
		Mode.HEROES:
			_fill_heroes(profile, reg)
		Mode.QUESTS:
			_fill_quests(profile, reg)
		Mode.BESTIARY:
			_fill_bestiary(profile, reg)
	for box in [_list, _footer]:
		_wrap_labels(box)


## No label may set a minimum width wider than the panel: they wrap instead.
func _wrap_labels(node: Node) -> void:
	for c in node.get_children():
		if c is Button and c.name != "SaveDeck":
			c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if c is Label:
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size.x = 0.0
		_wrap_labels(c)


## The dim covers the whole window, not only the safe area, so no band of board shows at the sides.
func _btn_w() -> float:
	return 76.0 if size.x < 420.0 else BTN_W


func _fit_scrim() -> void:
	if _scrim == null:
		return
	_scrim.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scrim.global_position = Vector2.ZERO
	_scrim.size = get_viewport_rect().size
	# a short landscape screen gives the list the height: tighter margins, a smaller heading
	var short := size.y < 460.0
	var tight := short or size.x < 420.0
	for side in ["left", "right", "top", "bottom"]:
		_center.add_theme_constant_override("margin_" + side, 4 if tight else MARGIN)
	_column.add_theme_constant_override("separation", 4 if short else 10)
	_title.add_theme_font_size_override("font_size", UiKit.SIZE_BODY if short else UiKit.SIZE_HEAD)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box != null:
		for m in ["content_margin_top", "content_margin_bottom"]:
			box.set(m, 8.0 if short else 16.0)


## Wide screens keep the wallet beside the title; a narrow one stacks it under the title so
## Back always has room.
func _place_wallet() -> void:
	var narrow := size.x < 520.0
	var want: Node = _title_box if narrow else _header
	if _wallet.get_parent() != want:
		_wallet.get_parent().remove_child(_wallet)
		want.add_child(_wallet)
		if not narrow:
			_header.move_child(_wallet, 1)


func _notice_text(status: int) -> String:
	if status == ProfileStore.Status.NEWER:
		return Loc.key("meta.save.newer")
	if status == ProfileStore.Status.BAD:
		return Loc.key("meta.save.bad")
	return ""


## Sorted so the cards the player has come first, then by what clears them, then by id.
func _sorted_ids(table: Dictionary, profile: Profile) -> Array:
	var ids: Array = table.keys()
	ids.sort_custom(func(a, b) -> bool:
		var ua: int = table[a].unlock_tier
		var ub: int = table[b].unlock_tier
		var la: bool = not Loadout.is_unlocked(ua, profile.cleared_tier)
		var lb: bool = not Loadout.is_unlocked(ub, profile.cleared_tier)
		if la != lb:
			return lb
		if ua != ub:
			return ua < ub
		return String(a) < String(b))
	return ids


func _fill_collection(profile: Profile, reg: DataRegistry) -> void:
	var size: int = reg.balance.deck_size
	var addable := false
	for id in _sorted_ids(reg.cards, profile):
		var def := reg.cards[id] as CardDef
		var open: bool = Loadout.is_unlocked(def.unlock_tier, profile.cleared_tier)
		var row := _row(def.icon_path, def.name_key, id, profile, open, def.rarity)
		var in_deck: bool = _draft.has(id)
		if open:
			var add := not in_deck
			var toggle := UiKit.button("meta.deck.remove" if in_deck else "meta.deck.add", add, UiKit.SIZE_SMALL)
			toggle.name = "Toggle_%s" % id
			toggle.custom_minimum_size = Vector2(_btn_w(), 48.0)
			# the deck holds exactly its size, so an Add with no room is off, and the footer
			# says why: a full deck must not go over and be refused only at Save
			toggle.disabled = add and _draft.size() >= size
			toggle.pressed.connect(_on_toggle.bind(id))
			row.add_child(toggle)
			if add:
				addable = true
		_list.add_child(row)
	if _draft.size() >= size and addable:
		var full := UiKit.key_label("meta.deck.full", UiKit.SIZE_SMALL, UiKit.DIM)
		full.name = "DeckFull"
		_footer.add_child(full)
	if _draft_reason != "":
		var why := UiKit.label(_draft_reason, UiKit.SIZE_SMALL, UiKit.BLOOD)
		why.name = "DeckReason"
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_footer.add_child(why)
	if _dirty():
		var unsaved := UiKit.key_label("meta.deck.unsaved", UiKit.SIZE_SMALL, UiKit.GOLD)
		unsaved.name = "DeckUnsaved"
		_footer.add_child(unsaved)
	elif _saved_tick:
		var ok := UiKit.key_label("meta.deck.saved", UiKit.SIZE_SMALL, UiKit.LEAF)
		ok.name = "DeckSaved"
		_footer.add_child(ok)
	if _leave_armed:
		var warn := UiKit.key_label("meta.deck.leave", UiKit.SIZE_SMALL, UiKit.BLOOD)
		warn.name = "DeckLeave"
		_footer.add_child(warn)
	# the count and Save deck share one row, so the list keeps the height
	var bar := UiKit.hbox(10)
	var count := UiKit.key_label("meta.deck.count", UiKit.SIZE_BODY, UiKit.PAPER if _draft.size() == size else UiKit.DIM, {"n": _draft.size(), "size": size})
	count.name = "DeckCount"
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(count)
	var save := UiKit.button("meta.deck.save", true, UiKit.SIZE_BODY)
	save.name = "SaveDeck"
	save.custom_minimum_size = Vector2(150.0, 48.0)
	save.pressed.connect(_on_save_deck)
	bar.add_child(save)
	_footer.add_child(bar)


func _fill_upgrade(profile: Profile, reg: DataRegistry) -> void:
	# what can be bought now comes first, then what is close, then what is at the top level
	var entries: Array = []
	# the deck you play with: the saved one, or the starter deck a profile without a save plays
	var playing: Array = profile.deck if not profile.deck.is_empty() else Array(Cards.starter_deck(reg.cards))
	for table in [reg.heroes, reg.cards]:
		for id in _sorted_ids(table, profile):
			var def: Resource = table[id]
			if not Loadout.is_unlocked(def.unlock_tier, profile.cleared_tier):
				continue
			var reasons := Leveling.check(profile, id, reg)
			var group := 0
			if not reasons.is_empty():
				group = 2 if String(reasons[0]["key"]) == Leveling.REASON_MAX else 1
			# nothing held, and not in the deck you are playing with: listed last, under its own header
			var chosen: StringName = profile.hero if profile.hero != &"" else &"rogue"
			var in_deck: bool = playing.has(id)
			if group != 2 and profile.copies_of(id) <= 0 and id != chosen and not in_deck:
				group = 3
			entries.append({"id": id, "def": def, "reasons": reasons, "group": group, "short": reasons.size(), "i": entries.size()})
	entries.sort_custom(func(a, b) -> bool:
		if a["group"] != b["group"]:
			return a["group"] < b["group"]
		if a["short"] != b["short"]:
			return a["short"] < b["short"]
		return a["i"] < b["i"])
	var header_added := false
	for e in entries:
		if e["group"] == 3 and not header_added:
			header_added = true
			var head := UiKit.key_label("meta.upgrade.unowned", UiKit.SIZE_SMALL, UiKit.GOLD)
			head.name = "UnownedHeader"
			_list.add_child(head)
		_list.add_child(_upgrade_row(e, profile, reg))


func _upgrade_row(e: Dictionary, profile: Profile, reg: DataRegistry) -> Control:
	var id: StringName = e["id"]
	var def: Resource = e["def"]
	var reasons: Array = e["reasons"]
	var rarity: int = def.rarity if def is CardDef else CardDef.Rarity.RARE
	var can: bool = reasons.is_empty()
	var maxed: bool = e["group"] == 2
	var lines := UiKit.vbox(2)
	var delta := _level_delta(def, profile.level_of(id), reg.balance)
	if delta != "" and not maxed:
		lines.add_child(UiKit.label(delta, UiKit.SIZE_SMALL, UiKit.LEAF if can else UiKit.DIM))
	var price := Leveling.cost(reg.balance, def, profile.level_of(id))
	var note := UiKit.label(_upgrade_note(price, reasons), UiKit.SIZE_SMALL, UiKit.DIM if can else UiKit.BLOOD)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(note)
	var row := _row(def.icon_path, def.name_key, id, profile, true, rarity, lines, e["group"] == 3)
	if not maxed:
		var go := UiKit.button("meta.upgrade.go", can, UiKit.SIZE_SMALL)
		go.name = "Level_%s" % id
		go.custom_minimum_size = Vector2(_btn_w(), 48.0)
		if not can:
			# cannot be bought: dimmed and flat, with the shortage on the row, never an orange button
			for st in ["normal", "hover", "pressed", "disabled", "focus"]:
				go.remove_theme_stylebox_override(st)
			go.theme_type_variation = &"BtnLocked"
		go.disabled = not can
		go.pressed.connect(_on_level.bind(id))
		row.add_child(go)
	return row


## What the next level adds, from the level curve (`Balance.level_step`). Empty for a card whose
## levels are written by hand, since nothing here says what they add.
func _level_delta(def: Resource, level: int, bal: Balance) -> String:
	if level < 1 or level >= bal.level_max:
		return ""
	if def is CardDef and (def as CardDef).level_scaling != CardDef.LevelScaling.STANDARD:
		return ""
	var now: float = 1.0 + bal.level_step * float(level - 1)
	var next: float = 1.0 + bal.level_step * float(level)
	if def is HeroDef:
		now = PlayerSim.level_mult(bal, level)
		next = PlayerSim.level_mult(bal, level + 1)
	var pct := int(roundf((next / now - 1.0) * 100.0))
	if pct <= 0:
		return ""
	var key := "meta.upgrade.delta.hero" if def is HeroDef else "meta.upgrade.delta"
	UiKit.used_keys.append(key)
	return Loc.key(key, {"n": pct})


func _upgrade_note(price: Dictionary, reasons: Array) -> String:
	if not reasons.is_empty():
		# every shortage on the row, so "Needs 120 more gold, Needs 3 more copies" is one glance
		var parts: Array[String] = []
		for r in reasons:
			parts.append(Loc.plural(String(r["key"]), int(r["n"]), {"n": Loc.num(float(r["n"]))}))
		return ", ".join(parts)
	return Loc.plural("meta.upgrade.price", int(price["copies"]), {"gold": Loc.num(float(price["gold"])), "copies": Loc.num(float(price["copies"]))})


func _fill_heroes(profile: Profile, reg: DataRegistry) -> void:
	var chosen: StringName = profile.hero if profile.hero != &"" else &"rogue"
	for id in _sorted_ids(reg.heroes, profile):
		var def := reg.heroes[id] as HeroDef
		var open: bool = Loadout.is_unlocked(def.unlock_tier, profile.cleared_tier)
		var row := _row(def.icon_path, def.name_key, id, profile, open, CardDef.Rarity.RARE)
		if open:
			var picked: bool = id == chosen
			var pick := UiKit.button("meta.hero.picked" if picked else "meta.hero.pick", not picked, UiKit.SIZE_SMALL)
			pick.name = "Pick_%s" % id
			pick.custom_minimum_size = Vector2(_btn_w(), 48.0)
			pick.disabled = picked
			pick.pressed.connect(_on_pick.bind(id))
			row.add_child(pick)
		_list.add_child(row)


## The roster of enemies, in the order they arrive. Locked kinds stay on the list, dimmed,
## with the threat that opens them, like the heroes. Every figure is read from the EnemyDef.
func _fill_bestiary(profile: Profile, reg: DataRegistry) -> void:
	var ids: Array = reg.enemies.keys()
	ids.sort_custom(func(a, b) -> bool:
		var da := reg.enemies[a] as EnemyDef
		var db := reg.enemies[b] as EnemyDef
		if da.tier != db.tier:
			return da.tier < db.tier
		if da.from_wave != db.from_wave:
			return da.from_wave < db.from_wave
		return String(a) < String(b))
	for id in ids:
		var def := reg.enemies[id] as EnemyDef
		var open: bool = Loadout.is_unlocked(def.tier, profile.cleared_tier)
		var px := 32 if size.x < 420.0 else ICON_PX
		var row := UiKit.hbox(10)
		row.name = "Enemy_%s" % id
		if def.icon_path != "" and ResourceLoader.exists(def.icon_path):
			row.add_child(UiKit.icon(def.icon_path, px))
		else:
			row.add_child(UiKit.chip(UiKit.rarity_color(CardDef.Rarity.COMMON), px))
		var text := UiKit.vbox(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(UiKit.label(Loc.key(def.name_key), UiKit.SIZE_BODY, UiKit.PAPER if open else UiKit.DIM))
		UiKit.used_keys.append_array(["meta.bestiary.wave", "meta.bestiary.hp", "meta.bestiary.armour", "meta.bestiary.flies"])
		# a locked kind is its icon, its name and the lock line: the threat is the gate, and
		# from_wave only counts once that threat is reached, so a wave number would mislead
		if open:
			var parts: Array[String] = [Loc.key("meta.bestiary.wave", {"n": def.from_wave}), Loc.key("meta.bestiary.hp", {"n": Loc.num(snappedf(def.hp_mult, 0.1))})]
			if def.armour > 0:
				parts.append(Loc.key("meta.bestiary.armour", {"n": def.armour}))
			if def.flying:
				parts.append(Loc.key("meta.bestiary.flies"))
			text.add_child(UiKit.label("  ·  ".join(parts), UiKit.SIZE_SMALL, UiKit.GOLD))
		var does := _enemy_does(def) if open else ""
		if does != "":
			text.add_child(UiKit.label(does, UiKit.SIZE_SMALL, UiKit.PAPER))
		if not open:
			text.add_child(UiKit.key_label("meta.locked", UiKit.SIZE_SMALL, UiKit.DIM, {"n": Loadout.tier_to_clear(def.tier)}))
		row.add_child(text)
		if not open:
			row.modulate = Color(1.0, 1.0, 1.0, 0.6)
		_list.add_child(row)


## What an enemy does that the numbers do not say, read from its behaviours and flags (never its
## id): one short clause per mechanic, joined with a comma.
func _enemy_does(def: EnemyDef) -> String:
	var bits: Array[String] = []
	var hunts := def.target == EnemyDef.Target.TOWER
	if def.casts_heal:
		bits.append(_does("meta.bestiary.heals"))
	for b in def.behaviours:
		if b == null:
			continue
		match b.kind:
			Behaviour.Kind.HEAL_AURA:
				bits.append(_does("meta.bestiary.heals"))
			Behaviour.Kind.RAISE_DEAD:
				bits.append(_does("meta.bestiary.raises"))
			Behaviour.Kind.SUBMERGE:
				bits.append(_does("meta.bestiary.burrows", {"d": Loc.num(b.duration), "i": Loc.num(b.interval)}))
			Behaviour.Kind.DISABLE_TOWER:
				bits.append(_does("meta.bestiary.hexes", {"d": Loc.num(b.duration)}))
			Behaviour.Kind.LEECH:
				bits.append(_does("meta.bestiary.leeches"))
			Behaviour.Kind.DIVE_TOWER:
				hunts = true
			Behaviour.Kind.SLOW_IMMUNE:
				bits.append(_does("meta.bestiary.slowproof"))
	if hunts:
		bits.append(_does("meta.bestiary.hunts"))
	return ", ".join(bits)


func _does(key: String, params: Dictionary = {}) -> String:
	UiKit.used_keys.append(key)
	return Loc.key(key, params)


func _fill_quests(profile: Profile, reg: DataRegistry) -> void:
	if profile.quest_ids.is_empty():
		_list.add_child(UiKit.key_label("quest.empty", UiKit.SIZE_BODY, UiKit.DIM))
	for id in profile.quest_ids:
		var def := reg.quests.get(id) as QuestDef
		if def == null:
			continue
		var done: bool = Quests.is_done(profile, def)
		var claimed: bool = Quests.is_claimed(profile, id)
		var row := UiKit.hbox(10)
		row.name = "Quest_%s" % id
		var text := UiKit.vbox(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := UiKit.key_label(def.name_key, UiKit.SIZE_BODY, UiKit.DIM if claimed else UiKit.PAPER, {"n": Loc.num(def.target), "tier": def.min_tier})
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(title)
		text.add_child(UiKit.key_label("quest.progress", UiKit.SIZE_SMALL, UiKit.GOLD, {"n": Loc.num(Quests.progress_of(profile, id)), "target": Loc.num(def.target)}))
		var pay_key := "quest.reward" if def.copies > 0 else "quest.reward.gold"
		text.add_child(UiKit.label(Loc.plural(pay_key, def.copies, {"gold": Loc.num(def.gold), "copies": Loc.num(def.copies)}), UiKit.SIZE_SMALL, UiKit.DIM))
		row.add_child(text)
		var claim_key := "quest.claimed" if claimed else ("quest.claim" if done else "quest.pending")
		var claim := UiKit.button(claim_key, done and not claimed, UiKit.SIZE_SMALL)
		claim.name = "Claim_%s" % id
		claim.custom_minimum_size = Vector2(_btn_w(), 48.0)
		claim.disabled = claimed or not done
		claim.pressed.connect(_on_claim.bind(id))
		row.add_child(claim)
		_list.add_child(row)
	_footer.add_child(UiKit.key_label("quest.reset", UiKit.SIZE_SMALL, UiKit.DIM))


## One row: the icon, the name with its level and copies, or the reason it is locked. The caller
## adds the row's button.
func _row(icon_path: String, name_key: String, id: StringName, profile: Profile, open: bool, rarity: int, note: Control = null, unowned: bool = false) -> HBoxContainer:
	var row := UiKit.hbox(10)
	row.name = "Row_%s" % id
	var mark: Control
	if icon_path != "" and ResourceLoader.exists(icon_path):
		mark = UiKit.icon(icon_path, 32 if size.x < 420.0 else ICON_PX)
	else:
		mark = UiKit.chip(UiKit.rarity_color(rarity), 32 if size.x < 420.0 else ICON_PX)
	row.add_child(mark)
	var text := UiKit.vbox(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := UiKit.label(Loc.key(name_key), UiKit.SIZE_BODY, UiKit.PAPER if open else UiKit.DIM)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size.x = 0.0
	text.add_child(name_label)
	if open and unowned:
		text.add_child(UiKit.key_label("meta.upgrade.notowned", UiKit.SIZE_SMALL, UiKit.DIM))
	elif open:
		text.add_child(UiKit.label(Loc.plural("meta.level", profile.copies_of(id), {"level": profile.level_of(id), "copies": Loc.num(profile.copies_of(id))}), UiKit.SIZE_SMALL, UiKit.GOLD))
	else:
		var reg: DataRegistry = Sim.catalog()
		var def: Resource = Leveling.def_of(reg, id)
		var tier: int = Loadout.tier_to_clear(def.unlock_tier) if def != null else 0
		text.add_child(UiKit.key_label("meta.locked", UiKit.SIZE_SMALL, UiKit.DIM, {"n": tier}))
	if note != null:
		text.add_child(note)
	row.add_child(text)
	if not open:
		row.modulate = Color(1.0, 1.0, 1.0, 0.6)
	return row


# --- intents ----------------------------------------------------------------------------

func _starting_draft() -> Array:
	var services := get_node_or_null("/root/Services")
	var reg: DataRegistry = Sim.catalog()
	if services != null and services.profile != null and not services.profile.deck.is_empty():
		return services.profile.deck.duplicate()
	if reg == null:
		return []
	return Array(Cards.starter_deck(reg.cards))


## Whether the draft differs from the deck the screen opened with.
func _dirty() -> bool:
	var a: Array = _draft.duplicate()
	var b: Array = _basis.duplicate()
	a.sort()
	b.sort()
	return a != b


func _on_toggle(id: StringName) -> void:
	if _draft.has(id):
		_draft.erase(id)
	else:
		var services := get_node_or_null("/root/Services")
		var reg: DataRegistry = Sim.catalog()
		if services == null or reg == null or services.profile == null:
			return
		if _draft.size() >= reg.balance.deck_size:
			return
		_draft.append(id)
	_draft_reason = ""
	_saved_tick = false
	_leave_armed = false
	refresh()


func _on_save_deck() -> void:
	var services := get_node_or_null("/root/Services")
	if services == null:
		return
	var reasons: Array = services.set_deck(_draft)
	if reasons.is_empty():
		_draft_reason = ""
		_basis = _draft.duplicate()
		_saved_tick = true
		_leave_armed = false
		refresh()
		return
	_draft_reason = Loc.key(String(reasons[0]["key"]), {"n": Loc.num(float(reasons[0]["n"]))})
	refresh()


func _on_level(id: StringName) -> void:
	var services := get_node_or_null("/root/Services")
	if services != null:
		services.level_up(id)


func _on_claim(id: StringName) -> void:
	var services := get_node_or_null("/root/Services")
	if services != null:
		services.claim_quest(id)


func _on_pick(id: StringName) -> void:
	var services := get_node_or_null("/root/Services")
	if services != null:
		services.set_hero(id)


func _on_profile_changed() -> void:
	if visible:
		refresh()


## Back on an edited deck warns once instead of dropping the changes without a word.
func _on_back() -> void:
	if mode == Mode.COLLECTION and not _leave_armed and _dirty():
		_leave_armed = true
		refresh()
		return
	_leave_armed = false
	_saved_tick = false
	hide_screen()
	closed.emit()
