class_name DataValidator
extends RefCounted
## The data rules of docs/ARCHITECTURE.md 6.2, V1 to V21.
##
## One entry point, because that is the contract tools/check_data.gd and the Data autoload both
## call:
##
##     static func validate_all(root := "res://data") -> Array[String]
##
## Each message is one problem in the shape of 6.3: `data/cards/x.tres: V4 l7 0.30 != l1 0.20
## * 1.6`. All problems are collected, never just the first, so a designer fixes one pass
## instead of twenty.
##
## The validator owns no game rule and no number: every limit it applies comes from the schema
## (DataSchema), the effect registry (EffectFields) or the balance resource it is validating.

const DEFAULT_ROOT := "res://data"


## Scan the data root, run every rule, and return the problems. Warnings are available from
## `validate()`; this entry point returns problems only, because every caller treats a
## non-empty result as "do not publish".
static func validate_all(root: String = DEFAULT_ROOT) -> Array[String]:
	return validate(DataRegistry.scan(root))["problems"]


## The full result for a scanned registry.
static func validate(reg: DataRegistry) -> Dictionary:
	var problems: Array[String] = []
	var warnings: Array[String] = []
	problems.append_array(reg.problems)
	var strings := _load_strings(reg.root)
	_check_balance(reg, problems, warnings)
	_check_v1_ids(reg, problems)
	_check_v2_required(reg, problems)
	_check_v3_ranges(reg, problems)
	_check_v4_level_scaling(reg, problems)
	_check_v5_effects(reg, problems)
	_check_v6_stacks(reg, problems)
	_check_v7_references(reg, problems)
	_check_v8_strings(reg, strings, problems)
	_check_v9_assets(reg, problems, warnings)
	_check_v10_bosses(reg, problems)
	_check_v11_enemy_tiers(reg, problems)
	_check_v12_tower_levels(reg, problems)
	_check_v13_tool_prices(reg, problems)
	_check_v14_unlocks(reg, problems)
	_check_v15_paired_arrays(reg, problems)
	_check_v16_offer_waves(reg, problems)
	_check_v17_predicates(reg, problems)
	_check_v18_name_keys(reg, problems)
	_check_v19_m_t(reg, problems)
	_check_v20_schema_version(reg, strings, problems)
	_check_v21_audio(reg, problems, warnings)
	_check_v22_threat_modifiers(reg, problems)
	_check_v23_boss_mechanics(reg, problems)
	_check_v24_wild_offer(reg, problems)
	_check_v25_quests(reg, problems)
	_check_v26_opening_counts(reg, problems)
	_check_v27_hero_primary(reg, problems)
	return {"problems": problems, "warnings": warnings}


# --- helpers --------------------------------------------------------------------------

static func _defs(reg: DataRegistry, key: String) -> Array:
	var out: Array = []
	for e in reg.entries.get(key, []):
		out.append(e["def"])
	return out


static func _entries(reg: DataRegistry, key: String) -> Array:
	return reg.entries.get(key, [])


static func _path_of(reg: DataRegistry, key: String, def: Resource) -> String:
	for e in reg.entries.get(key, []):
		if e["def"] == def:
			return String(e["path"])
	return "data/%s" % key


static func _problem(problems: Array[String], rel: String, rule: String, message: String) -> void:
	problems.append("%s: %s %s" % [rel, rule, message])


static func _warn(warnings: Array[String], rel: String, rule: String, message: String) -> void:
	warnings.append("%s: %s %s" % [rel, rule, message])


static func _js_round(v: float) -> float:
	return floor(v + 0.5)


## A string field of any def, "" when the class does not have it.
static func _str(def: Resource, field: String) -> String:
	if def == null or not (field in def):
		return ""
	return String(def.get(field))


static func _num(def: Resource, field: String) -> float:
	if def == null or not (field in def):
		return 0.0
	return float(def.get(field))


static func _arr(def: Resource, field: String) -> Array:
	if def == null or not (field in def):
		return []
	return def.get(field)


## A directory counts as "in use" once it holds any real file: .gitkeep and other dotfiles do
## not count, because every folder in the tree has one from the scaffold.
static func _dir_has_files(dir_path: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir_path):
		return false
	for f in DirAccess.get_files_at(dir_path):
		if not f.begins_with("."):
			return true
	return false


# --- balance --------------------------------------------------------------------------

## Does this path hold a file for the player?
##
## In an exported pack an imported asset is not at its source path: the pack holds the
## imported copy and a `<path>.import` sidecar that points at it, so FileAccess cannot see
## the source name while ResourceLoader can. Both are asked, and the editor answers the
## first one.
static func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


static func _check_balance(reg: DataRegistry, problems: Array[String], warnings: Array[String]) -> void:
	if reg.balance == null:
		if DirAccess.dir_exists_absolute(reg.root) and not _exists("%s/balance.tres" % reg.root):
			_problem(problems, "data/balance.tres", "V2", "the balance resource is missing; the game has no curves without it")
		return
	var bal := reg.balance
	var rel := "data/balance.tres"
	# V2: the nested resources and the tables the sim cannot run without
	if bal.caps == null:
		_problem(problems, rel, "V2", "caps is not set")
	if bal.perf == null:
		_problem(problems, rel, "V2", "perf is not set")
	for pair in [["difficulties", bal.difficulties], ["prop_kinds", bal.prop_kinds], ["prop_solids", bal.prop_solids],
			["gold_steps", bal.gold_steps], ["offer_waves", bal.offer_waves], ["mini_boss_waves", bal.mini_boss_waves],
			["copies_common", bal.copies_common], ["copies_rare", bal.copies_rare], ["copies_epic", bal.copies_epic],
			["max_stacks_by_rarity", bal.max_stacks_by_rarity]]:
		if (pair[1] as Array).is_empty():
			_problem(problems, rel, "V2", "%s is empty" % pair[0])
	# V3: the numbers a run divides by
	for field in ["sim_hz", "waves_per_run", "hp_base", "loot_hp_base", "count_base", "tower_dmg_mult", "tower_cd_mult", "tower_max_level", "level_max"]:
		if _num(bal, field) <= 0.0:
			_problem(problems, rel, "V3", "%s must be greater than 0, got %s" % [field, _num(bal, field)])
	for field in ["hp_growth", "loot_growth", "loot_flat_growth", "count_mult", "level_step"]:
		if _num(bal, field) <= 0.0:
			_problem(problems, rel, "V3", "%s must be greater than 0, got %s" % [field, _num(bal, field)])
	var pi_shares: float = bal.pi_weight_archer + bal.pi_weight_cannon + bal.pi_weight_hero
	if absf(pi_shares - 1.0) > 0.001:
		_problem(problems, rel, "V3", "the pi weights add up to %.3f, not 1" % pi_shares)
	if bal.pi_exponent < 0.0 or bal.pi_exponent > 1.0:
		_problem(problems, rel, "V3", "pi_exponent %.2f is outside 0..1" % bal.pi_exponent)
	if bal.deck_size < maxi(1, bal.hand_size):
		_problem(problems, rel, "V3", "deck_size %d is smaller than hand_size %d, so a hand could not be drawn" % [bal.deck_size, bal.hand_size])
	if bal.daily_quest_count < 1:
		_problem(problems, rel, "V3", "daily_quest_count %d is below 1" % bal.daily_quest_count)
	if bal.enemy_knockback < 0.0 or bal.enemy_knockback > 0.6:
		_problem(problems, rel, "V3", "enemy_knockback %.2f is outside 0..0.6 tiles" % bal.enemy_knockback)
	if bal.run_camera_zoom < 0.8 or bal.run_camera_zoom > 2.5:
		_problem(problems, rel, "V3", "run_camera_zoom %.2f is outside 0.8..2.5" % bal.run_camera_zoom)
	if bal.hit_tint_strength < 0.0 or bal.hit_tint_strength > 0.6:
		_problem(problems, rel, "V3", "hit_tint_strength %.2f is outside 0..0.6" % bal.hit_tint_strength)
	for add: float in [bal.shake_castle_hit, bal.shake_boss_death]:
		if add < 0.0 or add > 1.0:
			_problem(problems, rel, "V3", "a shake add of %.2f is outside 0..1" % add)
	if bal.shake_decay < 0.2 or bal.shake_decay > 5.0:
		_problem(problems, rel, "V3", "shake_decay %.2f is outside 0.2..5" % bal.shake_decay)
	if bal.shake_reach < 0.0 or bal.shake_reach > 1.0:
		_problem(problems, rel, "V3", "shake_reach %.2f is outside 0..1" % bal.shake_reach)
	if bal.boss_wave < 1 or bal.boss_wave > bal.waves_per_run:
		_problem(problems, rel, "V3", "boss_wave %d is outside 1..%d" % [bal.boss_wave, bal.waves_per_run])
	if bal.caps != null:
		var caps := bal.caps
		if caps.damage_product < 1.0:
			_problem(problems, rel, "V3", "caps.damage_product %s must be at least 1" % caps.damage_product)
		if caps.loot_mult < 1.0:
			_problem(problems, rel, "V3", "caps.loot_mult %s must be at least 1" % caps.loot_mult)
		for field in ["cost_floor", "last_stand_cap"]:
			var v: float = float(caps.get(field))
			if v <= 0.0 or v > 1.0:
				_problem(problems, rel, "V3", "caps.%s %s is outside (0, 1]" % [field, v])
		if caps.tool_spend_share <= 0.0 or caps.tool_spend_share > 1.0:
			_problem(problems, rel, "V3", "caps.tool_spend_share %s is outside (0, 1]" % caps.tool_spend_share)
		if caps.blood_pact_cap <= 0.0:
			_problem(problems, rel, "V3", "caps.blood_pact_cap %s must be greater than 0" % caps.blood_pact_cap)
		if caps.enemy_count_mult < 1.0:
			_problem(problems, rel, "V3", "caps.enemy_count_mult %s must be at least 1" % caps.enemy_count_mult)
	if bal.perf != null:
		if bal.perf.max_fps <= 0:
			_problem(problems, rel, "V3", "perf.max_fps must be greater than 0")
		if bal.perf.shadow_atlas_size <= 0:
			_problem(problems, rel, "V3", "perf.shadow_atlas_size must be greater than 0")
		if bal.perf.coin_visible_cap > bal.perf.max_pooled_coins:
			_problem(problems, rel, "V3", "perf.coin_visible_cap %d is above max_pooled_coins %d" % [bal.perf.coin_visible_cap, bal.perf.max_pooled_coins])
	if bal.max_stacks_by_rarity.size() != 3:
		_problem(problems, rel, "V3", "max_stacks_by_rarity needs one entry per rarity (common, rare, epic)")


# --- V1 -------------------------------------------------------------------------------

static func _check_v1_ids(reg: DataRegistry, problems: Array[String]) -> void:
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		var seen := {}
		for e in _entries(reg, key):
			var rel := String(e["path"])
			var def := e["def"] as Resource
			var id := String(e["id"])
			if id.is_empty():
				_problem(problems, rel, "V1", "no id; every content resource declares one (ARCHITECTURE 5)")
				continue
			var base := rel.get_file().get_basename()
			if id.to_snake_case() != base:
				_problem(problems, rel, "V1", "id \"%s\" does not match the file name (expected id.to_snake_case() == \"%s\")" % [id, base])
			if not _is_valid_id(id, key, def):
				_problem(problems, rel, "V1", "id \"%s\" is not camelCase%s" % [id, " (threats use tier_<nn>)" if key == "threats" else ""])
			if seen.has(id):
				_problem(problems, rel, "V1", "id \"%s\" is already used by %s" % [id, seen[id]])
			else:
				seen[id] = rel


static func _is_valid_id(id: String, key: String, def: Resource) -> bool:
	if key == "threats":
		var tier := int(_num(def, "tier"))
		if id == "tier_%02d" % tier:
			return true
	if id.is_empty() or not id[0].is_valid_identifier():
		return false
	if id[0] == "_" or id[0].to_upper() == id[0]:
		return false
	for i in id.length():
		var c := id[i]
		if not (c.is_valid_identifier() or c.is_valid_int()):
			return false
	return not id.contains("_")


# --- V2 -------------------------------------------------------------------------------

static func _check_v2_required(reg: DataRegistry, problems: Array[String]) -> void:
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		for e in _entries(reg, key):
			var def := e["def"] as Resource
			for field in DataSchema.REQUIRED_STRINGS.get(key, []):
				if _str(def, field).strip_edges().is_empty():
					_problem(problems, String(e["path"]), "V2", "required field \"%s\" is missing or empty" % field)


# --- V3 -------------------------------------------------------------------------------

static func _check_v3_ranges(reg: DataRegistry, problems: Array[String]) -> void:
	var boss_wave := int(_num(reg.balance, "boss_wave")) if reg.balance != null else 0
	for key in ["cards", "heroes", "enemies", "bosses", "towers", "tools", "threats", "runs", "pads"]:
		for e in _entries(reg, key):
			var def := e["def"] as Resource
			var rel := String(e["path"])
			match key:
				"cards":
					var stacks := int(_num(def, "max_stacks"))
					if stacks < 1 or stacks > 3:
						_problem(problems, rel, "V3", "max_stacks %d is outside 1..3" % stacks)
					if int(_num(def, "unlock_tier")) < -1:
						_problem(problems, rel, "V3", "unlock_tier %d is below -1" % int(_num(def, "unlock_tier")))
					if _arr(def, "effects").is_empty():
						_problem(problems, rel, "V3", "a card with no effects does nothing")
				"enemies":
					for field in ["hp_mult", "speed_mult", "value_mult", "radius"]:
						if _num(def, field) <= 0.0:
							_problem(problems, rel, "V3", "%s must be greater than 0, got %s" % [field, _num(def, field)])
					var share_start := _num(def, "share_start")
					var share_max := _num(def, "share_max")
					if share_start <= 0.0 or share_start > 1.0:
						_problem(problems, rel, "V3", "share_start %s is outside (0, 1]" % share_start)
					if share_max <= 0.0 or share_max > 1.0:
						_problem(problems, rel, "V3", "share_max %s is outside (0, 1]" % share_max)
					if share_start > share_max:
						_problem(problems, rel, "V3", "share_start %s is above share_max %s" % [share_start, share_max])
					var from_wave := int(_num(def, "from_wave"))
					if from_wave < 1:
						_problem(problems, rel, "V3", "from_wave %d is below 1" % from_wave)
					if boss_wave > 0 and from_wave > boss_wave:
						_problem(problems, rel, "V3", "from_wave %d is after the boss wave %d" % [from_wave, boss_wave])
					var tier := int(_num(def, "tier"))
					if tier < 0 or tier > 10:
						_problem(problems, rel, "V3", "tier %d is outside 0..10" % tier)
					if _num(def, "fly_height") < 0.0:
						_problem(problems, rel, "V3", "fly_height is below 0")
					if bool(def.get("flying")) != (_num(def, "fly_height") > 0.0):
						_problem(problems, rel, "V3", "flying and fly_height disagree: a flyer needs a height and a height means a flyer")
				"bosses":
					if _num(def, "hp_mult") <= 0.0:
						_problem(problems, rel, "V3", "hp_mult must be greater than 0")
					var b_tier := int(_num(def, "tier"))
					if b_tier < 0 or b_tier > 10:
						_problem(problems, rel, "V3", "tier %d is outside 0..10" % b_tier)
				"towers":
					if _num(def, "cost") <= 0.0:
						_problem(problems, rel, "V3", "cost must be greater than 0")
					if _num(def, "cooldown") <= 0.0:
						_problem(problems, rel, "V3", "cooldown must be greater than 0")
					if _num(def, "range") <= _num(def, "min_range"):
						_problem(problems, rel, "V3", "range %s is not above min_range %s" % [_num(def, "range"), _num(def, "min_range")])
					if int(_num(def, "max_levels")) < 1:
						_problem(problems, rel, "V3", "max_levels must be at least 1")
					if _num(def, "damage") <= 0.0 and _num(def, "aura_radius") <= 0.0 and _num(def, "slow_factor") <= 0.0:
						_problem(problems, rel, "V3", "a tower with no damage, no aura and no slow does nothing")
				"tools":
					var charges := int(_num(def, "charges"))
					if charges < 1 or charges > 3:
						_problem(problems, rel, "V3", "charges %d is outside 1..3" % charges)
					if _num(def, "price_base") <= 0.0:
						_problem(problems, rel, "V3", "price_base must be greater than 0")
					if _num(def, "price_per_wave") < 0.0:
						_problem(problems, rel, "V3", "price_per_wave is below 0")
				"threats":
					var t_tier := int(_num(def, "tier"))
					if t_tier < 0 or t_tier > 10:
						_problem(problems, rel, "V3", "tier %d is outside 0..10" % t_tier)
					if _num(def, "m_t") <= 0.0:
						_problem(problems, rel, "V3", "m_t must be greater than 0")
					if _num(def, "gold_mult") <= 0.0:
						_problem(problems, rel, "V3", "gold_mult must be greater than 0")
				"runs":
					if int(_num(def, "waves")) < 1:
						_problem(problems, rel, "V3", "waves must be at least 1")
					if int(_num(def, "boss_wave")) > int(_num(def, "waves")):
						_problem(problems, rel, "V3", "boss_wave %d is past the run's %d waves" % [int(_num(def, "boss_wave")), int(_num(def, "waves"))])
					if int(_num(def, "starting_coins")) < 0:
						_problem(problems, rel, "V3", "starting_coins is negative")
				"pads":
					var seen_index := {}
					for pad in _arr(def, "pads"):
						var p := pad as PadEntry
						if p == null:
							_problem(problems, rel, "V3", "a pad entry is not a PadEntry resource")
							continue
						if p.cost < 0.0:
							_problem(problems, rel, "V3", "pad %d cost %s is negative" % [p.index, p.cost])
						if p.unlock < 0:
							_problem(problems, rel, "V3", "pad %d unlock %d is negative" % [p.index, p.unlock])
						if seen_index.has(p.index):
							_problem(problems, rel, "V3", "pad index %d appears twice" % p.index)
						seen_index[p.index] = true


# --- V4 -------------------------------------------------------------------------------

static func _check_v4_level_scaling(reg: DataRegistry, problems: Array[String]) -> void:
	var level_max := int(_num(reg.balance, "level_max")) if reg.balance != null else 7
	var level_step := _num(reg.balance, "level_step") if reg.balance != null else 0.1
	if level_max < 2:
		return
	var factor := 1.0 + level_step * float(level_max - 1)
	for e in _entries(reg, "cards"):
		var card := e["def"] as CardDef
		if card == null or int(card.level_scaling) != CardDef.LevelScaling.STANDARD:
			continue
		for effect in card.effects:
			if effect == null:
				continue
			var want := effect.l1 * factor
			if absf(effect.l7 - want) > 0.000001 * maxf(1.0, absf(want)):
				_problem(problems, String(e["path"]), "V4", "%s l7 %s != l1 %s * %s" % [effect.field, effect.l7, effect.l1, factor])
	for e in _entries(reg, "tools"):
		var tool := e["def"] as ToolDef
		if tool == null or tool.effect == null:
			continue
		for pair in [["magnitude", tool.effect.magnitude_l1, tool.effect.magnitude_l7], ["duration", tool.effect.duration_l1, tool.effect.duration_l7]]:
			var l1: float = pair[1]
			var l7: float = pair[2]
			if l1 == 0.0 and l7 == 0.0:
				continue
			var want_t := l1 * factor
			if absf(l7 - want_t) > 0.000001 * maxf(1.0, absf(want_t)):
				_problem(problems, String(e["path"]), "V4", "%s l7 %s != l1 %s * %s" % [pair[0], l7, l1, factor])


# --- V5 -------------------------------------------------------------------------------

static func _check_v5_effects(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "cards"):
		var card := e["def"] as CardDef
		if card == null:
			continue
		for effect in card.effects:
			if effect == null:
				_problem(problems, String(e["path"]), "V5", "an effect is not a CardEffect resource")
				continue
			if not EffectFields.has(effect.field):
				_problem(problems, String(e["path"]), "V5", "field \"%s\" is not in effect_fields.gd" % effect.field)
				continue
			var want := EffectFields.mode_of(effect.field)
			if int(effect.mode) != want:
				_problem(problems, String(e["path"]), "V5", "%s mode %d does not match the registry's %d" % [effect.field, int(effect.mode), want])
			var lowest: float = EffectFields.floor_of(effect.field)
			if lowest != INF and minf(effect.l1, effect.l7) < lowest:
				_problem(problems, String(e["path"]), "V5", "%s is %s, below its floor of %s" % [effect.field, minf(effect.l1, effect.l7), lowest])
	for e in _entries(reg, "towers"):
		var tower := e["def"] as TowerDef
		if tower == null:
			continue
		for field in ["rate_mod", "splash_mod", "damage_mod", "boss_mod", "range_mod"]:
			var value: StringName = tower.get(field)
			if value == &"":
				continue
			if not EffectFields.has(value):
				_problem(problems, String(e["path"]), "V5", "%s \"%s\" is not in effect_fields.gd" % [field, value])
				continue
			# A tower mod is a multiplier the tower applies itself, so the field it names has to
			# be one: either a plain MUL, or a CUSTOM field whose consumer multiplies with its
			# own formula and cap (cannon_boss). An ADD or FLAG field cannot be a tower mod.
			var unit := EffectFields.unit_of(value)
			var mode := EffectFields.mode_of(value)
			if unit != "fraction" and unit != "multiplier":
				_problem(problems, String(e["path"]), "V5", "%s \"%s\" is a %s field, not a multiplier" % [field, value, unit])
			elif mode != CardEffect.Mode.MUL and mode != CardEffect.Mode.CUSTOM:
				_problem(problems, String(e["path"]), "V5", "%s \"%s\" has mode %d, which is not a multiplier" % [field, value, mode])
		# The per-tower mod is an amount added per tower of the line, so it may be ADD or MUL,
		# and it must carry a cap: a per-tower bonus with no ceiling is the pile agents.md 1.5
		# exists to stop, and CardMods can only enforce a cap the registry states.
		var per_tower: StringName = tower.per_tower_mod
		if per_tower != &"":
			if not EffectFields.has(per_tower):
				_problem(problems, String(e["path"]), "V5", "per_tower_mod \"%s\" is not in effect_fields.gd" % per_tower)
			elif EffectFields.unit_of(per_tower) != "fraction":
				_problem(problems, String(e["path"]), "V5", "per_tower_mod \"%s\" is a %s field, not a fraction" % [per_tower, EffectFields.unit_of(per_tower)])
			elif EffectFields.cap_of(per_tower, reg.balance.caps if reg.balance != null else null) == INF:
				_problem(problems, String(e["path"]), "V5", "per_tower_mod \"%s\" has no cap in the effect registry" % per_tower)


# --- V6 -------------------------------------------------------------------------------

static func _check_v6_stacks(reg: DataRegistry, problems: Array[String]) -> void:
	if reg.balance == null or reg.balance.max_stacks_by_rarity.size() != 3:
		return
	var allowance := reg.balance.max_stacks_by_rarity
	for e in _entries(reg, "cards"):
		var card := e["def"] as CardDef
		if card == null:
			continue
		var allowed: int = int(allowance[int(card.rarity)])
		if card.max_stacks > allowed:
			_problem(problems, String(e["path"]), "V6", "max_stacks %d is above the %s allowance %d" % [card.max_stacks, CardDef.Rarity.keys()[int(card.rarity)].to_lower(), allowed])


# --- V7 -------------------------------------------------------------------------------

static func _check_v7_references(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "pads"):
		for pad in _arr(e["def"], "pads"):
			var p := pad as PadEntry
			if p == null:
				continue
			if p.kind == PadEntry.Kind.BUILD:
				if p.tower_id == &"":
					_problem(problems, String(e["path"]), "V7", "pad %d is a build plot with no tower_id" % p.index)
				elif not reg.has("towers", p.tower_id):
					_problem(problems, String(e["path"]), "V7", "pad %d builds \"%s\", which is not a tower" % [p.index, p.tower_id])
			if p.kind == PadEntry.Kind.KENNEL and p.helper_kind != PadEntry.HelperKind.DOG:
				_problem(problems, String(e["path"]), "V7", "pad %d is a kennel without the dog helper" % p.index)
			if p.kind == PadEntry.Kind.PEON and p.helper_kind != PadEntry.HelperKind.PEON:
				_problem(problems, String(e["path"]), "V7", "pad %d is a peon hut without the peon helper" % p.index)
	for e in _entries(reg, "runs"):
		var run := e["def"] as RunDef
		if run == null:
			continue
		if run.pad_layout == &"":
			_problem(problems, String(e["path"]), "V7", "no pad_layout")
		elif not reg.has("pads", run.pad_layout):
			_problem(problems, String(e["path"]), "V7", "pad_layout \"%s\" is not a pad ring" % run.pad_layout)
		for tier in run.threat_tiers:
			if reg.threat_for_tier(tier) == null:
				_problem(problems, String(e["path"]), "V7", "threat tier %d has no ThreatDef" % tier)
		if run.reward == null:
			_problem(problems, String(e["path"]), "V7", "no reward")
	for e in _entries(reg, "threats"):
		var threat := e["def"] as ThreatDef
		if threat == null:
			continue
		if threat.new_enemy != &"" and not reg.has("enemies", threat.new_enemy):
			_problem(problems, String(e["path"]), "V7", "new_enemy \"%s\" is not an enemy" % threat.new_enemy)
		if threat.boss != &"" and not reg.has("bosses", threat.boss):
			_problem(problems, String(e["path"]), "V7", "boss \"%s\" is not a boss" % threat.boss)
		if threat.boss == &"":
			_problem(problems, String(e["path"]), "V7", "no boss for tier %d" % threat.tier)


# --- V8 -------------------------------------------------------------------------------

static func _check_v8_strings(reg: DataRegistry, strings: Dictionary, problems: Array[String]) -> void:
	var table: Dictionary = strings["rows"]
	var langs: Array = strings["langs"]
	var csv_rel := "data/i18n/strings.csv"
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		for e in _entries(reg, key):
			var def := e["def"] as Resource
			for field in ["name_key", "desc_key"]:
				var k := _str(def, field)
				if k.is_empty():
					continue
				if not _has_string(strings, k):
					_problem(problems, String(e["path"]), "V8", "%s \"%s\" is not in %s" % [field, k, csv_rel])
					continue
				if not table.has(k):
					# A pack ships the tables, not the rows; a table can prove a key exists and
					# nothing about how many language columns it has.
					continue
				var values: Array = table[k]
				if values.size() != langs.size():
					_problem(problems, String(e["path"]), "V8", "%s \"%s\" has %d values for %d languages" % [field, k, values.size(), langs.size()])
					continue
				# The first column is the source language and must be filled. A later column may
				# be empty: D5 ships English first and keeps the other columns in place, so a
				# missing translation is the state the decision names, not a data error. The
				# column still has to exist, which the size check above enforces.
				for i in values.size():
					if i > 0:
						continue
					if String(values[i]).is_empty():
						_problem(problems, String(e["path"]), "V8", "%s \"%s\" has an empty %s column" % [field, k, langs[i]])


# --- V9 -------------------------------------------------------------------------------

static func _check_v9_assets(reg: DataRegistry, problems: Array[String], warnings: Array[String]) -> void:
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		for e in _entries(reg, key):
			var def := e["def"] as Resource
			var rel := String(e["path"])
			var paths: Array = []
			for field in DataSchema.ASSET_FIELDS:
				var p := _str(def, field)
				if not p.is_empty():
					paths.append([field, p])
			if def is TowerDef:
				for field in DataSchema.TOWER_LEVEL_PATH_FIELDS:
					var list: Array = _arr(def, field)
					for i in list.size():
						paths.append(["%s[%d]" % [field, i], String(list[i])])
			if def is HeroDef:
				for weapon_field in ["sword", "alt"]:
					var w := def.get(weapon_field) as WeaponDef
					if w != null and not w.projectile_scene.is_empty():
						paths.append(["%s.projectile_scene" % weapon_field, w.projectile_scene])
			for pair in paths:
				_check_path(rel, String(pair[0]), String(pair[1]), problems, warnings)


static func _check_path(rel: String, field: String, path: String, problems: Array[String], warnings: Array[String]) -> void:
	if not path.begins_with("res://"):
		_problem(problems, rel, "V9", "%s \"%s\" is not a res:// path" % [field, path])
		return
	if _exists(path):
		return
	if _dir_has_files(path.get_base_dir()):
		_problem(problems, rel, "V9", "%s \"%s\" does not exist" % [field, path])
	else:
		_warn(warnings, rel, "V9", "%s \"%s\" is declared but its folder is still empty; it is not checked until the first file lands" % [field, path])


# --- V10 ------------------------------------------------------------------------------

static func _check_v10_bosses(reg: DataRegistry, problems: Array[String]) -> void:
	var threats := _defs(reg, "threats")
	var bosses := _defs(reg, "bosses")
	if threats.is_empty() or bosses.is_empty():
		return
	for e in _entries(reg, "threats"):
		var threat := e["def"] as ThreatDef
		if threat == null:
			continue
		var found := 0
		for b in bosses:
			if int(_num(b, "tier")) == threat.tier:
				found += 1
		if found != 1:
			_problem(problems, String(e["path"]), "V10", "tier %d has %d bosses; exactly one per tier" % [threat.tier, found])


# --- V11 ------------------------------------------------------------------------------

static func _check_v11_enemy_tiers(reg: DataRegistry, problems: Array[String]) -> void:
	if _defs(reg, "threats").is_empty():
		return
	for e in _entries(reg, "enemies"):
		var enemy := e["def"] as EnemyDef
		if enemy == null:
			continue
		var matched := false
		for t in _defs(reg, "threats"):
			if int(_num(t, "tier")) == enemy.tier:
				matched = true
				break
		if not matched:
			_problem(problems, String(e["path"]), "V11", "tier %d has no ThreatDef" % enemy.tier)


# --- V12 ------------------------------------------------------------------------------

static func _check_v12_tower_levels(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "towers"):
		var tower := e["def"] as TowerDef
		if tower == null:
			continue
		if tower.level_scenes.size() != tower.max_levels:
			_problem(problems, String(e["path"]), "V12", "level_scenes has %d entries for %d levels" % [tower.level_scenes.size(), tower.max_levels])
		if not tower.baked_meshes.is_empty() and tower.baked_meshes.size() != tower.max_levels:
			_problem(problems, String(e["path"]), "V12", "baked_meshes has %d entries for %d levels" % [tower.baked_meshes.size(), tower.max_levels])


# --- V13 ------------------------------------------------------------------------------

## Every tool's charges together must land between the two shares of a tier 0 run's income
## that Balance declares. The income is estimated from Balance: the guaranteed wave, boss and
## first-clear gold plus the loot the wave curve pays for a normal wave's enemies. tests/
## test_data.gd pins this estimate to the simulation's own curve, so the two cannot drift.
static func estimated_run_income(bal: Balance) -> float:
	if bal == null:
		return 0.0
	var difficulty := bal.difficulties[0] if not bal.difficulties.is_empty() else null
	var count_mult := difficulty.count if difficulty != null else bal.count_mult
	var loot_mult := difficulty.loot if difficulty != null else 1.0
	var income := float(bal.gold_per_wave * bal.waves_per_run) + float(bal.gold_boss) + float(bal.gold_first_clear)
	var loot := 0.0
	for wave in range(1, bal.waves_per_run + 1):
		var count := _js_round((bal.count_base + bal.count_per_wave * float(wave)) * count_mult)
		var loot_hp := bal.loot_hp_base * pow(bal.loot_growth, float(mini(wave, bal.loot_flat_after) - 1)) * pow(bal.loot_flat_growth, float(maxi(0, wave - bal.loot_flat_after)))
		var value := maxf(float(bal.min_value), _js_round(pow(loot_hp, bal.loot_exponent) * loot_mult))
		loot += count * value
	return income + loot


static func _check_v13_tool_prices(reg: DataRegistry, problems: Array[String]) -> void:
	if reg.balance == null:
		return
	var income := estimated_run_income(reg.balance)
	if income <= 0.0:
		return
	for e in _entries(reg, "tools"):
		var tool := e["def"] as ToolDef
		if tool == null:
			continue
		# the price at the middle of a run, bought for every charge
		var total := float(tool.charges) * (float(tool.price_base) + float(tool.price_per_wave) * float(reg.balance.waves_per_run) * 0.5)
		var share := total / income
		if share < reg.balance.tool_price_share_min or share > reg.balance.tool_price_share_max:
			_problem(problems, String(e["path"]), "V13", "all charges cost %s, %.2f%% of a tier 0 run's income, outside %.1f%% to %.1f%%" % [total, share * 100.0, reg.balance.tool_price_share_min * 100.0, reg.balance.tool_price_share_max * 100.0])


# --- V14 ------------------------------------------------------------------------------

static func _check_v14_unlocks(reg: DataRegistry, problems: Array[String]) -> void:
	for key in ["cards", "heroes", "tools", "towers"]:
		for e in _entries(reg, key):
			var tier := int(_num(e["def"], "unlock_tier"))
			if tier < -1 or tier > 10:
				_problem(problems, String(e["path"]), "V14", "unlock_tier %d is outside -1..10; no content unlocks after tier 10" % tier)
	if _defs(reg, "threats").is_empty():
		return
	for e in _entries(reg, "threats"):
		var threat := e["def"] as ThreatDef
		if threat == null or threat.tier == 0:
			continue
		var found := 0
		for key in ["cards", "heroes", "tools", "towers"]:
			for d in _defs(reg, key):
				if int(_num(d, "unlock_tier")) == threat.tier:
					found += 1
		if found == 0:
			_problem(problems, String(e["path"]), "V14", "no card, hero, tool or tower unlocks at tier %d" % threat.tier)


# --- V15 ------------------------------------------------------------------------------

static func _check_v15_paired_arrays(reg: DataRegistry, problems: Array[String]) -> void:
	if reg.balance == null:
		return
	var bal := reg.balance
	var steps := bal.gold_steps.size()
	for pair in [["copies_common", bal.copies_common], ["copies_rare", bal.copies_rare], ["copies_epic", bal.copies_epic]]:
		if (pair[1] as Array).size() != steps:
			_problem(problems, "data/balance.tres", "V15", "%s has %d entries for %d gold steps" % [pair[0], (pair[1] as Array).size(), steps])


# --- V16 ------------------------------------------------------------------------------

static func _check_v16_offer_waves(reg: DataRegistry, problems: Array[String]) -> void:
	if reg.balance == null:
		return
	var bal := reg.balance
	var last := 0
	for wave in bal.offer_waves:
		if wave <= last:
			_problem(problems, "data/balance.tres", "V16", "offer_waves is not strictly increasing at %d" % wave)
		if wave >= bal.boss_wave:
			_problem(problems, "data/balance.tres", "V16", "offer wave %d is not before the boss wave %d" % [wave, bal.boss_wave])
		last = wave


# --- V26 ------------------------------------------------------------------------------

## The opening's own wave counts: a wave that exists, a count of at least one, and never more
## than the curve would give that wave, so the table can only ever take the edge off the
## opening and never add an enemy the curve did not ask for.
static func _check_v26_opening_counts(reg: DataRegistry, problems: Array[String]) -> void:
	if reg.balance == null:
		return
	var bal := reg.balance
	for i in range(bal.opening_counts.size()):
		var wave: int = i + 1
		var stated: int = bal.opening_counts[i]
		var curve: float = bal.count_base + bal.count_per_wave * float(wave)
		if wave > bal.waves_per_run:
			_problem(problems, "data/balance.tres", "V26", "opening_counts states wave %d, past the run's %d waves" % [wave, bal.waves_per_run])
		if stated < 1:
			_problem(problems, "data/balance.tres", "V26", "opening_counts states %d enemies for wave %d" % [stated, wave])
		elif float(stated) > curve:
			_problem(problems, "data/balance.tres", "V26", "opening_counts gives wave %d %d enemies, more than the curve's %.1f" % [wave, stated, curve])


# --- V27 ------------------------------------------------------------------------------

## The weapon a hero leads with: sword or bow, never a flask or a falcon (those are the second
## slot's shapes), and the weapon it names has to be on the def, or a bow-primary hero would
## stand there with nothing to fire.
static func _check_v27_hero_primary(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "heroes"):
		var hero := e["def"] as HeroDef
		if hero == null:
			continue
		if hero.primary != WeaponDef.Kind.SWORD and hero.primary != WeaponDef.Kind.BOW:
			_problem(problems, String(e["path"]), "V27", "primary is %d; a hero leads with the sword or the bow" % hero.primary)
		if hero.primary == WeaponDef.Kind.SWORD and hero.sword == null:
			_problem(problems, String(e["path"]), "V27", "primary is the sword and the def has no sword")
		if hero.primary == WeaponDef.Kind.BOW and hero.alt == null:
			_problem(problems, String(e["path"]), "V27", "primary is the bow and the def has no bow in its second slot")


# --- V17 ------------------------------------------------------------------------------

static func _check_v17_predicates(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "cards"):
		var card := e["def"] as CardDef
		if card == null:
			continue
		for predicate in card.requires:
			if not CardPredicates.has(predicate):
				_problem(problems, String(e["path"]), "V17", "requires \"%s\" is not a known predicate" % predicate)


# --- V18 ------------------------------------------------------------------------------

static func _check_v18_name_keys(reg: DataRegistry, problems: Array[String]) -> void:
	var seen := {}
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		for e in _entries(reg, key):
			var k := _str(e["def"], "name_key")
			if k.is_empty():
				continue
			if seen.has(k):
				_problem(problems, String(e["path"]), "V18", "name_key \"%s\" is already used by %s" % [k, seen[k]])
			else:
				seen[k] = String(e["path"])


# --- V19 ------------------------------------------------------------------------------

static func _check_v19_m_t(reg: DataRegistry, problems: Array[String]) -> void:
	var rows: Array = []
	for e in _entries(reg, "threats"):
		rows.append([int(_num(e["def"], "tier")), _num(e["def"], "m_t"), String(e["path"])])
	rows.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	var last := -1.0
	for row in rows:
		if float(row[1]) < last:
			_problem(problems, String(row[2]), "V19", "m_t %s is below the previous tier's %s" % [row[1], last])
		last = float(row[1])


# --- V20 ------------------------------------------------------------------------------

static func _check_v20_schema_version(reg: DataRegistry, strings: Dictionary, problems: Array[String]) -> void:
	var table: Dictionary = strings["rows"]
	if not _has_string(strings, "schema_version"):
		_problem(problems, "data/i18n/strings.csv", "V20", "no schema_version row")
	elif table.has("schema_version"):
		for value in table["schema_version"]:
			if int(String(value)) != DataSchema.SCHEMA_VERSION:
				_problem(problems, "data/i18n/strings.csv", "V20", "schema_version %s does not match %d" % [value, DataSchema.SCHEMA_VERSION])
	else:
		for t in strings.get("tables", []):
			var value := String((t as Translation).get_message("schema_version"))
			if int(value) != DataSchema.SCHEMA_VERSION:
				_problem(problems, "data/i18n/strings.csv", "V20", "schema_version %s does not match %d" % [value, DataSchema.SCHEMA_VERSION])
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		for e in _entries(reg, key):
			_check_version(e, problems)
	if reg.balance != null and reg.balance.schema_version != DataSchema.SCHEMA_VERSION:
		_problem(problems, "data/balance.tres", "V20", "schema_version %d does not match %d" % [reg.balance.schema_version, DataSchema.SCHEMA_VERSION])


static func _check_version(e: Dictionary, problems: Array[String]) -> void:
	var def := e["def"] as ContentDef
	if def != null and def.schema_version != DataSchema.SCHEMA_VERSION:
		_problem(problems, String(e["path"]), "V20", "schema_version %d does not match %d" % [def.schema_version, DataSchema.SCHEMA_VERSION])


# --- strings.csv ----------------------------------------------------------------------

static func _load_strings(root: String) -> Dictionary:
	var out := {"rows": {}, "langs": []}
	var path := "%s/i18n/strings.csv" % root
	if not FileAccess.file_exists(path):
		# An exported pack does not carry the CSV; it carries the tables generated from it.
		return _strings_from_translations(root)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _strings_from_translations(root)
	var lines := f.get_as_text().split("\n", false)
	if lines.is_empty():
		return _strings_from_translations(root)
	var header := _csv_fields(lines[0])
	if header.is_empty() or String(header[0]) != "key":
		# The pack answered for the CSV with the translation table it was generated into,
		# which is not text; read the tables instead.
		return _strings_from_translations(root)
	var langs: Array = out["langs"]
	for i in range(1, header.size()):
		langs.append(header[i])
	for i in range(1, lines.size()):
		var fields := _csv_fields(lines[i])
		if fields.is_empty() or String(fields[0]).is_empty():
			continue
		var values: Array = []
		for j in range(1, fields.size()):
			values.append(fields[j])
		(out["rows"] as Dictionary)[fields[0]] = values
	return out


## The same rows, read back out of the shipped translation tables.
##
## A pack holds `strings.<lang>.translation` and not the CSV they were generated from, so a
## release build validates its keys against the strings the game actually ships. The rows
## line up with `langs` in the order the tables are found, which is what the CSV reader
## produces as well.
static func _strings_from_translations(root: String) -> Dictionary:
	var out := {"rows": {}, "langs": [], "tables": []}
	var langs: Array = out["langs"]
	var tables: Array = out["tables"]
	for lang in ["en", "es"]:
		var path := "%s/i18n/strings.%s.translation" % [root, lang]
		if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
			continue
		var table := ResourceLoader.load(path) as Translation
		if table == null:
			continue
		langs.append(lang)
		tables.append(table)
	return out


## Is this key in the string table?
##
## The CSV answers by row. A pack answers with the tables generated from it, and an
## OptimizedTranslation can say whether it holds a key but cannot list its keys, so the
## tables are asked one key at a time instead of being read into rows.
static func _has_string(strings: Dictionary, key: String) -> bool:
	if (strings["rows"] as Dictionary).has(key):
		return true
	# An OptimizedTranslation answers get_message() and nothing else: its key list and
	# has_message() are both empty because the messages live in a hash table, not in the
	# Translation dictionary those two read. An empty answer is a missing key here, which is
	# the case V8 already fails on for an empty source column.
	for table in strings.get("tables", []):
		if not String((table as Translation).get_message(key)).is_empty():
			return true
	return false


static func _csv_fields(line: String) -> Array:
	var out: Array = []
	var cur := ""
	var quoted := false
	for i in line.length():
		var c := line[i]
		if c == "\"":
			quoted = not quoted
		elif c == "," and not quoted:
			out.append(cur.strip_edges())
			cur = ""
		elif c != "\r":
			cur += c
	out.append(cur.strip_edges())
	return out


# --- V21 ------------------------------------------------------------------------------

## The audio map: every cue and track points at a file that exists, every level is in range,
## every structured event names a cue, and no WAV in the folder is orphaned.
static func _check_v21_audio(reg: DataRegistry, problems: Array[String], warnings: Array[String]) -> void:
	var entries: Array = reg.entries.get("audio", [])
	if entries.is_empty():
		_problem(problems, "data/audio", "V21", "no audio map; nothing in the game can make a sound")
		return
	if entries.size() > 1:
		for e in entries:
			_problem(problems, String(e["path"]), "V21", "one audio map only; there are %d" % entries.size())
	var audio := entries[0]["def"] as AudioDef
	var rel := String(entries[0]["path"])
	for field in ["master_gain", "sfx_gain", "music_gain"]:
		var v: float = float(audio.get(field))
		if v <= 0.0 or v > 1.0:
			_problem(problems, rel, "V21", "%s %s is outside (0, 1]" % [field, v])
	if audio.max_voices < 1:
		_problem(problems, rel, "V21", "max_voices must be at least 1")
	if audio.hear_range <= 0.0:
		_problem(problems, rel, "V21", "hear_range must be greater than 0")
	var used: Array[String] = []
	for id in audio.cues:
		var cue: Dictionary = audio.cues[id]
		var row := "%s cue %s" % [rel, id]
		var path := String(cue.get("file", ""))
		if path == "":
			_problem(problems, row, "V21", "no file")
			continue
		if not path.begins_with("res://assets/audio/sfx/") or path.get_extension() != "wav":
			_problem(problems, row, "V21", "%s is not a WAV under assets/audio/sfx (ASSETS.md 12.1)" % path)
		elif not _exists(path):
			_problem(problems, row, "V21", "%s does not exist" % path)
		used.append(path)
		if float(cue.get("gain", 0.0)) <= 0.0:
			_problem(problems, row, "V21", "gain must be greater than 0")
		if float(cue.get("gap", 0.0)) < 0.0:
			_problem(problems, row, "V21", "gap cannot be negative")
		if float(cue.get("pitch", 0.0)) < 0.0:
			_problem(problems, row, "V21", "pitch cannot be negative")
		if float(cue.get("db", 0.0)) < 0.0:
			_problem(problems, row, "V21", "db cannot be negative")
	if audio.pitch_variation < 0.0:
		_problem(problems, rel, "V21", "pitch_variation cannot be negative")
	if audio.gain_variation_db < 0.0:
		_problem(problems, rel, "V21", "gain_variation_db cannot be negative")
	for type in audio.events:
		var sound: StringName = audio.events[type]
		if not audio.cues.has(sound):
			_problem(problems, rel, "V21", "event %s plays %s, which is not a cue" % [type, sound])
	if not audio.cues.has(audio.ui_press):
		_problem(problems, rel, "V21", "ui_press %s is not a cue, so no button can sound" % audio.ui_press)
	for button in audio.button_cues:
		var cue: StringName = audio.button_cues[button]
		if not audio.cues.has(cue):
			_problem(problems, rel, "V21", "button %s plays %s, which is not a cue" % [button, cue])
	for outcome in audio.outcome_cues:
		var stinger: StringName = audio.outcome_cues[outcome]
		if not audio.cues.has(stinger):
			_problem(problems, rel, "V21", "outcome %s plays %s, which is not a cue" % [outcome, stinger])
	# every hero's level 7 active has a moment: a hero that fires one silently is the bug this
	# map exists to stop, so a missing cue is a problem and not a warning
	for hero_id in reg.heroes:
		var hero = reg.heroes[hero_id]
		if hero.active == null:
			continue
		var active_sfx: StringName = hero.active.sfx
		# a hero whose active button is off has no press, so it needs no cue; one that does
		# press must sound, and a cue that is set must resolve either way
		if active_sfx == &"" and hero.active_button:
			_problem(problems, String(hero.path), "V21", "hero %s's active plays nothing" % hero_id)
		elif active_sfx != &"" and not audio.cues.has(active_sfx):
			_problem(problems, String(hero.path), "V21", "hero %s's active plays %s, which is not a cue" % [hero_id, active_sfx])
	if audio.music_fade_seconds < 0.0:
		_problem(problems, rel, "V21", "music_fade_seconds cannot be negative")
	for context in audio.music:
		var track: Dictionary = audio.music[context]
		var path := String(track.get("file", ""))
		if not path.begins_with("res://assets/audio/music/") or path.get_extension() != "ogg":
			_problem(problems, rel, "V21", "music %s: %s is not an OGG under assets/audio/music (ASSETS.md 12.2)" % [context, path])
		elif not _exists(path):
			_problem(problems, rel, "V21", "music %s: %s does not exist" % [context, path])
	for sound in audio.music_cues:
		var context: StringName = audio.music_cues[sound]
		if not audio.music.has(context):
			_problem(problems, rel, "V21", "sound %s switches to music %s, which is not a track" % [sound, context])
		elif not audio.cues.has(sound):
			_problem(problems, rel, "V21", "music cue %s is not a sound" % sound)
	# a file nothing can play is dead weight in the pck, so it is a warning, not silence
	var dir := DirAccess.open("res://assets/audio/sfx")
	if dir != null:
		for f in dir.get_files():
			if f.get_extension() != "wav":
				continue
			var path := "res://assets/audio/sfx/%s" % f
			if not used.has(path):
				_warn(warnings, path, "V21", "no cue plays this file; it ships and never sounds")


# --- V22 ------------------------------------------------------------------------------

## The threat tier's modifiers (ARCHITECTURE 5.10). Every row has a consumer in the simulation,
## so a row that would make its consumer nonsense is a boot failure instead of a tier that
## quietly plays like the one below it.
static func _check_v22_threat_modifiers(reg: DataRegistry, problems: Array[String]) -> void:
	var hand: int = int(_num(reg.balance, "hand_size"))
	var waves: int = int(_num(reg.balance, "waves_per_run"))
	for e in _entries(reg, "threats"):
		var threat := e["def"] as ThreatDef
		if threat == null:
			continue
		var rel := String(e["path"])
		if threat.modifier != null:
			_check_modifier(reg, problems, rel, threat.modifier, hand, waves)
		for row in threat.modifiers:
			if row == null:
				_problem(problems, rel, "V22", "a null row in modifiers changes nothing")
				continue
			_check_modifier(reg, problems, rel, row, hand, waves)


static func _check_v23_boss_mechanics(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "bosses"):
		var boss := e["def"] as BossDef
		if boss == null or boss.mechanic == null:
			continue
		var rel := String(e["path"])
		_check_mechanic(problems, rel, boss.mechanic, false)
		if boss.mechanic.kind == Mechanic.Kind.PHASES:
			if boss.mechanic.phases.is_empty():
				_problem(problems, rel, "V23", "a phases mechanic states no phases")
			var last: float = 2.0
			for ph in boss.mechanic.phases:
				if ph == null:
					_problem(problems, rel, "V23", "a null phase changes nothing")
					continue
				if ph.at <= 0.0 or ph.at > 1.0 or ph.at >= last:
					_problem(problems, rel, "V23", "phase at %s is outside (0, 1] or not below the phase before it" % ph.at)
				last = ph.at
				if ph.speed_mult <= 0.0 or ph.damage_mult <= 0.0:
					_problem(problems, rel, "V23", "a phase needs speed and damage multipliers above 0")
				for pm in ph.mechanics:
					if pm == null or pm.kind == Mechanic.Kind.PHASES:
						_problem(problems, rel, "V23", "a phase carries a null mechanic or a phases mechanic")
					else:
						_check_mechanic(problems, rel, pm, true)
		elif not boss.mechanic.phases.is_empty():
			_problem(problems, rel, "V23", "only a phases mechanic carries phases")


static func _check_mechanic(problems: Array[String], rel: String, m: Mechanic, in_phase: bool) -> void:
	var kind := String(Mechanic.Kind.keys()[int(m.kind)]).to_lower()
	match m.kind:
		Mechanic.Kind.AURA:
			if m.radius <= 0.0 or m.value < 0.0 or m.value2 < 0.0:
				_problem(problems, rel, "V23", "aura needs a reach above 0 and bonuses of 0 or more")
		Mechanic.Kind.SHIELD_WHILE:
			if m.value <= 0.0 or m.value > 1.0:
				_problem(problems, rel, "V23", "shield_while value %s is outside (0, 1]" % m.value)
		Mechanic.Kind.RAISE, Mechanic.Kind.DISABLE_TOWERS:
			if m.interval <= 0.0:
				_problem(problems, rel, "V23", "%s needs an interval above 0" % kind)
			if m.kind == Mechanic.Kind.DISABLE_TOWERS and m.duration <= 0.0:
				_problem(problems, rel, "V23", "disable_towers needs a duration above 0")
		Mechanic.Kind.SUBMERGE:
			if m.duration <= 0.0 or m.interval <= m.duration:
				_problem(problems, rel, "V23", "submerge needs 0 < duration < interval")
		Mechanic.Kind.ARMOUR, Mechanic.Kind.DIVE, Mechanic.Kind.SAPPER_PAIRS, Mechanic.Kind.DRAIN:
			if m.value < 0.0:
				_problem(problems, rel, "V23", "%s needs a value of 0 or more" % kind)
		Mechanic.Kind.PHASES:
			if in_phase:
				_problem(problems, rel, "V23", "phases inside a phase")


static func _check_modifier(reg: DataRegistry, problems: Array[String], rel: String,
		row: Modifier, hand: int, waves: int) -> void:
	var kind := String(Modifier.Kind.keys()[int(row.kind)]).to_lower()
	match row.kind:
		Modifier.Kind.LOOT, Modifier.Kind.HP, Modifier.Kind.COUNT, Modifier.Kind.SPEED:
			_positive_modifier(problems, rel, kind, row.value)
		Modifier.Kind.CASTLE, Modifier.Kind.COST, Modifier.Kind.BOSS, Modifier.Kind.CLEAR_HEAL, Modifier.Kind.CASTLE_DAMAGE:
			_positive_modifier(problems, rel, kind, row.value)
		Modifier.Kind.MAGE:
			_positive_modifier(problems, rel, kind, row.value)
			if row.target == &"" or not reg.has("enemies", row.target):
				_problem(problems, rel, "V22", "mage modifier names \"%s\", which is not an enemy kind" % row.target)
			if row.value2 < 0.0 or row.value2 > 1.0:
				_problem(problems, rel, "V22", "mage heal %s is outside 0..1 of maximum health" % row.value2)
		Modifier.Kind.ELITE:
			_positive_modifier(problems, rel, kind, row.value)
			if row.target != &"" and not reg.has("enemies", row.target):
				_problem(problems, rel, "V22", "elite modifier names \"%s\", which is not an enemy kind" % row.target)
			if row.at_waves.is_empty():
				_problem(problems, rel, "V22", "elite modifier states no waves, so no escort ever arrives")
			for w in row.at_waves:
				if w < 1 or (waves > 0 and w > waves):
					_problem(problems, rel, "V22", "elite modifier lands on wave %d, outside 1..%d" % [w, waves])
		Modifier.Kind.OFFERS:
			if row.value > 0.0 and (float(int(row.value)) != row.value or int(row.value) > hand):
				_problem(problems, rel, "V22", "offers modifier states a hand of %s; it is a whole number of cards up to %d" % [row.value, hand])
			if row.value2 < 0.0:
				_problem(problems, rel, "V22", "offers modifier states a negative reroll multiplier %s" % row.value2)


static func _positive_modifier(problems: Array[String], rel: String, kind: String, value: float) -> void:
	if value <= 0.0:
		_problem(problems, rel, "V22", "%s modifier needs a value above 0, got %s" % [kind, value])


# --- V24 ------------------------------------------------------------------------------

## A run's wild offer names one of its offers: 0 for none, else 1 up to how many offers the
## run holds (its own offer_waves, or the balance's when it states none).
static func _check_v24_wild_offer(reg: DataRegistry, problems: Array[String]) -> void:
	for e in _entries(reg, "runs"):
		var run := e["def"] as RunDef
		if run == null:
			continue
		var offers: int = run.offer_waves.size()
		if offers == 0 and reg.balance != null:
			offers = reg.balance.offer_waves.size()
		if run.wild_offer < 0 or run.wild_offer > offers:
			_problem(problems, str(e["path"]), "V24", "wild_offer %d is not 0 or one of the run's %d offers" % [run.wild_offer, offers])


# --- V25 ------------------------------------------------------------------------------

## The quest pool: every quest counts something, asks for at least one, pays something, and
## names a tier a run can be played at; the pool holds at least a day's worth.
static func _check_v25_quests(reg: DataRegistry, problems: Array[String]) -> void:
	var rows: Array = _entries(reg, "quests")
	for e in rows:
		var quest := e["def"] as QuestDef
		if quest == null:
			continue
		var path := String(e["path"])
		if int(quest.kind) < 0 or int(quest.kind) >= QuestDef.Kind.size():
			_problem(problems, path, "V25", "kind %d is not a quest kind" % int(quest.kind))
		if quest.target < 1:
			_problem(problems, path, "V25", "target %d is below 1" % quest.target)
		if quest.gold < 0 or quest.copies < 0 or quest.gold + quest.copies <= 0:
			_problem(problems, path, "V25", "a quest pays gold or copies, and never a negative amount")
		if quest.min_tier < 0:
			_problem(problems, path, "V25", "min_tier %d is negative" % quest.min_tier)
	if reg.balance != null and not rows.is_empty() and rows.size() < reg.balance.daily_quest_count:
		_problem(problems, "data/quests", "V25", "the pool holds %d quests and a day offers %d" % [rows.size(), reg.balance.daily_quest_count])
