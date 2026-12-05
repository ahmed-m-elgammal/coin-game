extends SceneTree
## coinkeep T8.1: the card mod engine.
##
## Usage:  godot --headless --script tests/test_card_mods.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## The claims, in the order the task states them:
##
##   registry  every field in effect_fields.gd names exactly one consumer, that function
##             exists, and every cap in Caps names exactly one function that enforces it.
##   fields    every field moves its consumer's output away from neutral. One probe per field,
##             through the real system function, so a field that is declared and never read
##             fails here instead of shipping as a dead card.
##   caps      each of the eight caps individually: the value is held at the ceiling, and the
##             pre-cap number is shown to be past it, so the check is not passing on a value
##             that never reached the cap.
##   modes     the five CardEffect modes combine the way the registry says they do.
##   deck      one deck builds the same mods twice, in any order, and the damage product keeps
##             the ratio a deck built.
##
## The data set is the real one. Cards are built in code here on purpose: the probe is about
## the engine, and T8.2 is where the 60 real cards land.

const DT := 1.0 / 60.0
## A probe card's own id. It never touches data/cards, so no registry has it.
const PROBE := &"t81Probe"

## How much of a field the probe card states, by mode. Big enough to move a number, small
## enough not to overflow anything.
const PROBE_MUL := 0.5
const PROBE_ADD := 1.0
const PROBE_FLAG := 0.5
const PROBE_CUSTOM := 2.0

var problems: Array[String] = []
var checks: int = 0
var reg: DataRegistry = null
var bal: Balance = null


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_card_mods: coinkeep T8.1 card mod engine")
	reg = Sim.catalog()
	if reg == null or not reg.is_frozen() or reg.balance == null:
		print("test_card_mods: ERROR the real data set is not playable")
		print("test_card_mods: RESULT: FAIL")
		return 2
	bal = reg.balance
	_check_registry()
	_check_fields()
	_check_caps()
	_check_modes()
	_check_deck()
	if problems.is_empty():
		print("test_card_mods: %d checks, %d fields, %d caps, 0 problems" % [checks, EffectFields.FIELDS.size(), EffectFields.CAP_OWNERS.size()])
		print("test_card_mods: RESULT: PASS")
		return 0
	for p in problems:
		print("  FAIL ", p)
	print("test_card_mods: %d checks, %d problems" % [checks, problems.size()])
	print("test_card_mods: RESULT: FAIL")
	return 1


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		problems.append(message)


func _expect_near(got: float, want: float, message: String) -> void:
	checks += 1
	if absf(got - want) > 1e-6:
		problems.append("%s: got %s want %s" % [message, got, want])


# --- the deck a probe builds ------------------------------------------------------------

## One card with one effect, as the engine sees it: a CardDef whose single effect names the
## field, with the mode the registry declares for it.
func _probe_card(field: StringName, amount: float) -> CardDef:
	var mode: int = EffectFields.mode_of(field)
	var effect := CardEffect.new()
	effect.field = field
	effect.mode = mode
	effect.l1 = amount
	effect.l7 = amount
	var card := CardDef.new()
	card.id = PROBE
	card.effects = [effect]
	return card


## Mods for one field at one amount, built the way a run builds them.
func _mods_for(field: StringName, amount: float) -> CardMods:
	var cards: Dictionary = {PROBE: _probe_card(field, amount)}
	return CardMods.from_counts({PROBE: 1}, {}, cards, bal)


## Mods with several fields at once, for the caps that are a product.
func _mods_for_many(pairs: Dictionary) -> CardMods:
	var cards: Dictionary = {}
	var counts: Dictionary = {}
	var i: int = 0
	for field in pairs:
		var id := StringName("probe%d" % i)
		var card := _probe_card(field, float(pairs[field]))
		card.id = id
		cards[id] = card
		counts[id] = 1
		i += 1
	return CardMods.from_counts(counts, {}, cards, bal)


## A run with the given mods on it. The mods are swapped in after create, so the probe sees
## exactly one field moved and nothing else about the run changed.
func _state_with(mods: CardMods, seed_value: int = 2026) -> SimState:
	var st: SimState = Sim.create(seed_value, 0, [], bal)
	st.mods = mods
	return st


## The amount a probe card states for a field, by its declared mode.
func _probe_amount(field: StringName) -> float:
	# a card that states the count the baseline volley already fires would be invisible against a
	# deck with no Arrow Rain, so the probe states a count above the baseline
	if field == &"arrow_rain_shots":
		return float(bal.arrow_rain_baseline_shots + 2)
	match EffectFields.mode_of(field):
		CardEffect.Mode.MUL:
			return PROBE_MUL
		CardEffect.Mode.ADD:
			return PROBE_ADD
		CardEffect.Mode.FLAG_ADD:
			return PROBE_FLAG
		CardEffect.Mode.CUSTOM:
			return PROBE_CUSTOM
	return PROBE_FLAG


# --- registry: one consumer and one cap owner per row -----------------------------------

func _check_registry() -> void:
	var names: Array[StringName] = EffectFields.names()
	_expect(names.size() == EffectFields.FIELDS.size(), "names() returns %d of %d fields" % [names.size(), EffectFields.FIELDS.size()])
	var sorted_names: Array[StringName] = names.duplicate()
	sorted_names.sort()
	_expect(sorted_names == names, "names() is not sorted, so a stable dump is not stable")
	var consumers: Dictionary = {}
	for field in names:
		var consumer: String = EffectFields.consumer_of(field)
		_expect(consumer != "", "%s names no consumer" % field)
		_expect(_function_exists(consumer), "%s: consumer \"%s\" is not a function under res://sim" % [field, consumer])
		_expect(EffectFields.unit_of(field) != "", "%s declares no unit" % field)
		consumers[consumer] = int(consumers.get(consumer, 0)) + 1
	_expect(consumers.size() > 0, "no field names a consumer")
	var cap_fields: Array[StringName] = _caps_fields()
	_expect(cap_fields.size() == 9, "Caps has %d rows, expected the nine in ARCHITECTURE 5.2" % cap_fields.size())
	for cap_field in cap_fields:
		var owner: String = EffectFields.cap_owner_of(cap_field)
		_expect(owner != "", "caps.%s has no enforcement site in EffectFields.CAP_OWNERS" % cap_field)
		_expect(_function_exists(owner), "caps.%s: owner \"%s\" is not a function under res://sim" % [cap_field, owner])
	_expect(EffectFields.CAP_OWNERS.size() == cap_fields.size(), "CAP_OWNERS names %d caps, Caps has %d" % [EffectFields.CAP_OWNERS.size(), cap_fields.size()])


## The property names of Caps, read off a blank instance so the test cannot drift from it.
func _caps_fields() -> Array[StringName]:
	var out: Array[StringName] = []
	var probe := Caps.new()
	for p in probe.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		if int(p["type"]) != TYPE_FLOAT:
			continue
		out.append(StringName(p["name"]))
	out.sort()
	return out


## True when `file.gd:function` names a function that exists. The consumer column is the
## contract, so a renamed function fails here instead of at the first card that uses it.
func _function_exists(spec: String) -> bool:
	var parts: PackedStringArray = spec.split(":")
	if parts.size() != 2:
		return false
	var path: String = "res://sim/%s" % parts[0]
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text: String = f.get_as_text()
	f.close()
	return text.contains("func %s(" % parts[1])


# --- fields: every field reaches its consumer -------------------------------------------

## One probe per field. The probe builds a state, calls the consumer the registry names, and
## returns a number from the far side of it: a health, a price, a timer, a count.
const PROBES := {
	&"archer_dmg": "damage", &"cannon_dmg": "damage", &"sword_dmg": "damage",
	&"wolf_dmg": "damage", &"wolf_boss_mult": "damage", &"cannon_boss": "damage",
	&"flyer_dmg": "damage", &"boss_dmg": "damage", &"undead_dmg": "damage",
	&"execute_dmg": "damage", &"berserk": "damage", &"last_stand": "damage",
	&"coin_dmg": "damage", &"all_dmg": "damage",
	&"armour_pierce": "hit", &"armour_reduce": "hit", &"armour_strip": "hit",
	&"archer_slow": "hit", &"cannon_burn": "hit",
	&"archer_range": "tower", &"tower_range": "tower", &"archer_rate": "tower",
	&"cannon_rate": "tower", &"cannon_splash": "tower", &"cannon_splash_flat": "tower",
	&"archer_rate_per_tower": "tower",
	&"multi_shot": "fire", &"focus_dmg": "fire", &"tower_aura": "fire",
	&"chain_shots": "fire", &"arrow_rain_shots": "fire", &"arrow_rain_every": "fire",
	&"hero_speed": "player", &"dash_distance": "player", &"hero_rate": "player",
	&"magnet_radius": "player", &"whirlwind": "player", &"whirlwind_reach": "player",
	&"castle_max_hp": "castle", &"castle_heal": "castle", &"castle_armor": "castle",
	&"thorns": "castle", &"castle_turret": "castle", &"second_wind": "castle",
	&"burrow_reveal": "castle", &"castle_slow": "castle", &"wall_burn": "castle",
	&"loot": "waves", &"enemy_count": "waves", &"clear_heal": "waves",
	&"wave_gold": "waves", &"interest": "waves", &"interest_cap": "waves",
	&"table_share": "waves", &"per_kill_gold": "waves",
	&"pad_cost": "pads", &"upgrade_cost": "pads",
	&"tool_cost": "tools",
	&"wolf_count": "helpers", &"free_peon": "helpers", &"helper_count": "helpers",
	&"peon_capacity": "helpers",
	&"pierce": "pierce", &"heal_mult": "heal",
}

## Fields whose effect only means something with another field already on, so both states
## carry the base and only the probed field differs. `interest_cap` is the only one: a ceiling
## with no interest to hold back moves no number.
const PROBE_BASE := {
	&"interest_cap": {&"interest": 0.05},
	&"whirlwind_reach": {&"whirlwind": 1.0},
	# the volley only fires when a card states how many arrows it is, so the interval is probed
	# with the count already on the deck and only the interval varying
	&"arrow_rain_every": {&"arrow_rain_shots": 3.0},
}


func _check_fields() -> void:
	for field in EffectFields.names():
		var probe_name: String = String(PROBES.get(field, ""))
		if probe_name == "":
			_expect(false, "%s has no probe in tests/test_card_mods.gd" % field)
			continue
		var base: Dictionary = PROBE_BASE.get(field, {})
		var plain_mods: CardMods = _mods_for_many(base)
		var carded_mods: CardMods = _mods_for_many(_with_field(base, field, _probe_amount(field)))
		var plain: float = _probe(probe_name, _state_with(plain_mods), field)
		var carded: float = _probe(probe_name, _state_with(carded_mods), field)
		_expect(plain == plain and carded == carded, "%s: probe returned NaN" % field)
		_expect(absf(carded - plain) > 1e-6, "%s does not reach its consumer (%s): probe %s -> %s with the card, %s without" % [field, EffectFields.consumer_of(field), probe_name, carded, plain])


func _with_field(base: Dictionary, field: StringName, amount: float) -> Dictionary:
	var out: Dictionary = {}
	for k in base:
		out[k] = base[k]
	out[field] = amount
	return out


func _probe(kind: String, st: SimState, field: StringName) -> float:
	match kind:
		"damage": return _probe_damage(st, field)
		"hit": return _probe_hit(st, field)
		"tower": return _probe_tower(st, field)
		"fire": return _probe_fire(st, field)
		"player": return _probe_player(st, field)
		"castle": return _probe_castle(st, field)
		"waves": return _probe_waves(st, field)
		"pads": return Pads.cost_of(st, 100.0, field == &"upgrade_cost")
		"tools": return Tools.price_of(st, _tool())
		"helpers": return _probe_helpers(st, field)
		"pierce": return _probe_pierce(st, field)
		"heal": return _probe_heal(st, field)
	return NAN


func _enemy(id: int, x: float, y: float, hp: float) -> SimState.EnemyState:
	var e := SimState.EnemyState.new()
	e.id = id
	e.kind = &"warrior"
	e.x = x
	e.y = y
	e.hp = hp
	e.max_hp = hp
	e.r = 0.3
	e.speed = 1.0
	e.vuln = 1.0
	return e


func _tool() -> ToolDef:
	var def := ToolDef.new()
	def.id = &"probeTool"
	def.charges = 1
	def.price_base = 10
	def.price_per_wave = 2
	return def


func _probe_damage(st: SimState, field: StringName) -> float:
	var e: SimState.EnemyState = _enemy(1, st.bal.base_x + 2.0, st.bal.base_y, 100.0)
	var source: String = "archer"
	var damage_mod: StringName = &""
	var boss_mod: StringName = &""
	var tower = null
	match field:
		&"archer_dmg":
			damage_mod = &"archer_dmg"
		&"cannon_dmg":
			source = "cannon"
			damage_mod = &"cannon_dmg"
		&"sword_dmg":
			source = "sword"
			damage_mod = &"sword_dmg"
		&"wolf_dmg":
			source = "dog"
			damage_mod = &"wolf_dmg"
		&"wolf_boss_mult":
			source = "dog"
			boss_mod = &"wolf_boss_mult"
			e.boss = true
		&"cannon_boss":
			source = "cannon"
			boss_mod = &"cannon_boss"
			e.boss = true
		&"flyer_dmg":
			e.fly = 1.0
		&"boss_dmg":
			e.boss = true
		&"undead_dmg":
			e.undead = true
		&"execute_dmg":
			e.hp = 10.0
		&"berserk":
			source = "sword"
			st.base_hp = st.base_max * 0.1
		&"last_stand":
			st.base_hp = st.base_max * 0.5
			tower = SimState.BuildingState.new()
		&"coin_dmg":
			source = "sword"
			st.coin_charge = 10.0
	return Enemies.card_damage(st, e, 10.0, source, damage_mod, boss_mod, tower)


func _probe_hit(st: SimState, field: StringName) -> float:
	var e: SimState.EnemyState = _enemy(1, st.bal.base_x, st.bal.base_y, 100.0)
	e.armour = 3.0
	var source: String = "archer"
	match field:
		&"armour_reduce":
			source = "sword"
		&"armour_strip", &"cannon_burn":
			source = "cannon"
	var through: float = Enemies.apply_hit(st, e, 10.0, source)
	match field:
		&"armour_strip":
			return e.strip
		&"archer_slow":
			return e.slow_t
		&"cannon_burn":
			return e.burn_t
	return through


func _probe_tower(st: SimState, field: StringName) -> float:
	var kind: StringName = &"archer"
	if field == &"cannon_rate" or field == &"cannon_splash" or field == &"cannon_splash_flat":
		kind = &"cannon"
	var b := SimState.BuildingState.new()
	b.type = kind
	b.x = st.bal.base_x + 2.0
	b.y = st.bal.base_y
	b.level = 1
	b.stats_dirty = true
	st.buildings.append(b)
	if field == &"archer_rate_per_tower":
		var second := SimState.BuildingState.new()
		second.type = &"archer"
		second.x = st.bal.base_x - 2.0
		second.y = st.bal.base_y
		second.level = 1
		st.buildings.append(second)
	BalanceMath.tower_stats_into(st, b, 1.0)
	match field:
		&"archer_range", &"tower_range":
			return b.s_range
		&"archer_rate", &"cannon_rate", &"archer_rate_per_tower":
			return b.s_interval
		&"cannon_splash", &"cannon_splash_flat":
			return b.s_splash
	return b.s_dmg


func _probe_fire(st: SimState, field: StringName) -> float:
	var b := SimState.BuildingState.new()
	b.type = &"archer"
	b.x = st.bal.base_x + 2.0
	b.y = st.bal.base_y
	b.level = 1
	b.stats_dirty = true
	st.buildings.append(b)
	var near: SimState.EnemyState = _enemy(1, st.bal.base_x + 2.0, st.bal.base_y + 1.0, 100.0)
	st.enemies.append(near)
	if field == &"focus_dmg":
		# a second, healthier enemy further from the castle: Focus Fire must take that one
		var far: SimState.EnemyState = _enemy(2, st.bal.base_x + 2.6, st.bal.base_y + 0.4, 400.0)
		st.enemies.append(far)
	if field == &"tower_aura":
		st.player.x = b.x
		st.player.y = b.y + 1.0
	var volleys: int = 1
	if field == &"chain_shots" or field == &"arrow_rain_shots" or field == &"arrow_rain_every":
		volleys = 4
	for i in range(volleys):
		b.cd = 0.0
		Towers.update_buildings(st, DT)
	var first = st.shots[0] if st.shots.size() > 0 else null
	match field:
		&"multi_shot", &"chain_shots", &"arrow_rain_shots", &"arrow_rain_every":
			return float(st.shots.size())
		&"focus_dmg":
			return float(first.target_id) + first.dmg if first != null else -1.0
		&"tower_aura":
			return first.dmg if first != null else -1.0
	return float(st.shots.size())


func _probe_player(st: SimState, field: StringName) -> float:
	var p: SimState.PlayerState = st.player
	match field:
		&"hero_speed", &"dash_distance":
			PlayerSim.update_player(st, DT, 1.0, 0.0)
			return p.x
		&"hero_rate":
			st.enemies.append(_enemy(1, p.x + 0.5, p.y, 100.0))
			p.cd = 0.0
			PlayerSim.update_player(st, DT, 0.0, 0.0)
			return p.cd
		&"magnet_radius":
			var c := SimState.DropState.new()
			c.id = 5
			c.x = p.x + 2.5
			c.y = p.y
			c.z = 0.0
			c.age = 1.0
			c.worth = 1.0
			st.drops.append(c)
			PlayerSim.update_player(st, DT, 0.0, 0.0)
			return c.x
		&"whirlwind":
			st.enemies.append(_enemy(1, p.x + 0.4, p.y, 100.0))
			st.enemies.append(_enemy(2, p.x + 0.8, p.y, 100.0))
			p.cd = 0.0
			PlayerSim.update_player(st, DT, 0.0, 0.0)
			return (100.0 - st.enemies[0].hp) + (100.0 - st.enemies[1].hp)
		&"whirlwind_reach":
			# the second enemy stands outside the balance's cleave circle, so only a card that
			# reaches further can touch it
			var outside: float = st.bal.sword_range + st.bal.whirlwind_reach_pad + 0.5
			st.enemies.append(_enemy(1, p.x + 0.4, p.y, 100.0))
			st.enemies.append(_enemy(2, p.x + outside, p.y, 100.0))
			p.cd = 0.0
			PlayerSim.update_player(st, DT, 0.0, 0.0)
			return 100.0 - st.enemies[1].hp
	return 0.0


func _probe_castle(st: SimState, field: StringName) -> float:
	match field:
		&"castle_max_hp", &"castle_heal":
			st.base_hp = st.base_max * 0.5
			Sim._apply_castle_cards(st)
			return st.base_max * 1000.0 + st.base_hp
		&"castle_turret":
			var far: SimState.EnemyState = _enemy(1, st.bal.base_x + 2.0, st.bal.base_y, 100.0)
			st.enemies.append(far)
			st.turret_t = 0.0
			Enemies.update_enemies(st, DT)
			return far.hp
		&"burrow_reveal":
			var hidden: SimState.EnemyState = _enemy(1, st.bal.base_x + 2.0, st.bal.base_y, 100.0)
			hidden.submerged = true
			st.enemies.append(hidden)
			Enemies.update_enemies(st, DT)
			return (0.0 if hidden.submerged else 1.0) + hidden.vuln
		&"castle_slow":
			var walker: SimState.EnemyState = _enemy(1, st.bal.base_x + 2.5, st.bal.base_y, 100.0)
			st.enemies.append(walker)
			Enemies.update_enemies(st, DT)
			return walker.x
		&"castle_armor", &"thorns", &"second_wind", &"wall_burn":
			var hitter: SimState.EnemyState = _enemy(1, st.bal.base_x + 1.5, st.bal.base_y, 100.0)
			hitter.dmg = 1.0 if field == &"second_wind" else 10.0
			hitter.atk_rate = 2.0
			hitter.atk = 0.0
			st.enemies.append(hitter)
			if field == &"second_wind":
				st.base_hp = st.base_max * 0.15
			Enemies.update_enemies(st, DT)
			if field == &"thorns" or field == &"wall_burn":
				return hitter.hp
			return st.base_hp
	return 0.0


func _probe_waves(st: SimState, field: StringName) -> float:
	match field:
		&"loot":
			var e: SimState.EnemyState = _enemy(1, st.bal.base_x, st.bal.base_y, 10.0)
			e.value = 10.0
			Waves._dress(st, e, &"warrior")
			return e.value
		&"enemy_count":
			return Waves.count_mult(st)
		&"clear_heal":
			st.wave = 1
			st.spawn_left = 0
			st.enemies.clear()
			st.base_hp = st.base_max * 0.5
			st.wave_timer = st.bal.wave_break_time + 1.0
			Waves.update_waves(st, 0.0)
			return st.base_hp
		&"per_kill_gold":
			st.player.coins = 0.0
			var dead: SimState.EnemyState = _enemy(1, st.bal.base_x, st.bal.base_y, 1.0)
			dead.value = 1.0
			Enemies.kill_enemy(st, dead, null, "sword")
			return st.player.coins
		&"wave_gold", &"interest", &"interest_cap", &"table_share":
			st.player.coins = 5000.0
			if field == &"table_share":
				var b := SimState.BuildingState.new()
				b.type = &"archer"
				b.table = 100.0
				st.buildings.append(b)
			Waves.wave_end_bonus(st)
			return st.player.coins
	return 0.0


func _probe_helpers(st: SimState, field: StringName) -> float:
	if field == &"peon_capacity":
		var h := SimState.HelperState.new()
		h.kind = &"peon"
		h.level = 1
		return Helpers.capacity(st, h)
	Helpers.sync_from_mods(st)
	return float(st.helpers.size())


func _probe_pierce(st: SimState, field: StringName) -> float:
	var first: SimState.EnemyState = _enemy(1, st.bal.base_x, st.bal.base_y, 100.0)
	var second: SimState.EnemyState = _enemy(2, st.bal.base_x + 0.4, st.bal.base_y, 100.0)
	var third: SimState.EnemyState = _enemy(3, st.bal.base_x + 0.8, st.bal.base_y, 100.0)
	st.enemies.append(first)
	st.enemies.append(second)
	st.enemies.append(third)
	var s := SimState.ShotState.new()
	s.id = 10
	s.type = &"bow"
	s.source = "bow"
	s.x = first.x
	s.y = first.y
	s.z = st.bal.shot_target_z
	s.z0 = st.bal.shot_target_z
	s.tx = first.x
	s.ty = first.y
	s.tz = st.bal.shot_target_z
	s.speed = st.bal.bow_speed
	s.dmg = 10.0
	s.dist0 = 0.0
	s.target = first
	s.target_id = first.id
	st.shots.append(s)
	Projectiles.update_shots(st, DT)
	return (100.0 - second.hp) + (100.0 - third.hp)


func _probe_heal(st: SimState, field: StringName) -> float:
	var mage: SimState.EnemyState = _enemy(1, st.bal.base_x + 1.0, st.bal.base_y, 100.0)
	mage.casts_heal = true
	mage.cast = 0.0
	var hurt: SimState.EnemyState = _enemy(2, st.bal.base_x + 1.5, st.bal.base_y, 100.0)
	hurt.hp = 10.0
	st.enemies.append(mage)
	st.enemies.append(hurt)
	Enemies.shaman_cast(st, mage, DT)
	return hurt.hp


# --- caps: one check each, and the number is shown to be past the ceiling ----------------

func _check_caps() -> void:
	# damage_product: archer damage x archer rate x all damage, scaled together
	var deck: CardMods = _mods_for_many({&"archer_dmg": 0.96, &"archer_rate": 0.96})
	var raw_product: float = 1.96 * 1.96
	_expect(raw_product > bal.caps.damage_product, "the damage product deck must be past the cap for this check to mean anything")
	var product: float = deck.get_field(&"archer_dmg") * deck.get_field(&"archer_rate") * deck.get_field(&"all_dmg")
	_expect_near(product, bal.caps.damage_product, "caps.damage_product is not held")
	_expect_near(deck.get_field(&"archer_dmg"), deck.get_field(&"archer_rate"), "caps.damage_product did not keep the deck's ratio")

	# loot_mult
	var loot: CardMods = _mods_for(&"loot", 1.0)
	_expect(2.0 > bal.caps.loot_mult, "the loot deck must be past the cap")
	_expect_near(loot.loot(), bal.caps.loot_mult, "caps.loot_mult is not held")

	# cost_floor: a card that takes 100% off still pays the floor
	var free_pad: CardMods = _mods_for(&"pad_cost", -1.0)
	var cheap: float = Pads.cost_of(_state_with(free_pad), 100.0)
	_expect(0.0 < 100.0 * bal.caps.cost_floor, "the cost floor deck must be past the floor")
	_expect_near(cheap, 100.0 * bal.caps.cost_floor, "caps.cost_floor is not held on a build plot")
	var free_upgrade: CardMods = _mods_for(&"upgrade_cost", -1.0)
	var cheap_upgrade: float = Pads.cost_of(_state_with(free_upgrade), 100.0, true)
	_expect_near(cheap_upgrade, 100.0 * bal.caps.cost_floor, "caps.cost_floor is not held on an upgrade plot")

	# tool_spend_share: 8% of a run's income, and not a coin more
	var income: float = 1000.0
	_expect(Tools.within_spend_share(bal, income * bal.caps.tool_spend_share, income), "caps.tool_spend_share rejects its own ceiling")
	_expect(not Tools.within_spend_share(bal, income * bal.caps.tool_spend_share + 1.0, income), "caps.tool_spend_share lets a run past its ceiling")
	_expect(not Tools.within_spend_share(bal, income * 0.09, income), "caps.tool_spend_share 0.08 lets 9% through")

	# hero_level_mult: the hero's own level curve stops at the cap
	var hero: SimState = Sim.create(2026, 0, [], bal)
	hero.hero_level = bal.level_max
	_expect_near(PlayerSim.weapon_mult(hero), bal.caps.hero_level_mult, "a level 7 hero is not at caps.hero_level_mult")
	hero.hero_level = bal.level_max * 3
	_expect_near(PlayerSim.weapon_mult(hero), bal.caps.hero_level_mult, "caps.hero_level_mult is not held past level 7")

	# wolf_increment: the pack bonus is written as +96%, so the ceiling on the value is 1.96
	var pack: CardMods = _mods_for(&"wolf_dmg", 2.0)
	_expect(3.0 > 1.0 + bal.caps.wolf_increment, "the wolf deck must be past the cap")
	_expect_near(pack.get_field(&"wolf_dmg"), 1.0 + bal.caps.wolf_increment, "caps.wolf_increment is not held")

	# last_stand_cap: 5% a percent of a castle at zero would be +500%
	var stand: CardMods = _mods_for(&"last_stand", 0.05)
	_expect(0.05 * 100.0 > bal.caps.last_stand_cap, "the last stand deck must be past the cap")
	_expect_near(stand.last_stand_bonus(1.0), bal.caps.last_stand_cap, "caps.last_stand_cap is not held")
	_expect_near(stand.last_stand_bonus(0.1), 0.5, "last stand is not proportional below its cap")

	# blood_pact_cap: the bible caps what one blood pact may add to all damage at 2.1
	var pact: CardMods = _mods_for(&"all_dmg", 5.0)
	_expect(6.0 > bal.caps.blood_pact_cap, "the blood pact deck must be past the cap")
	_expect_near(pact.get_field(&"all_dmg"), bal.caps.blood_pact_cap, "caps.blood_pact_cap is not held")

	# enemy_count_mult
	var swarm: CardMods = _mods_for(&"enemy_count", 2.0)
	_expect(3.0 > bal.caps.enemy_count_mult, "the enemy count deck must be past the cap")
	_expect_near(swarm.enemy_count(), bal.caps.enemy_count_mult, "caps.enemy_count_mult is not held")


# --- modes ------------------------------------------------------------------------------

func _check_modes() -> void:
	var mul: CardMods = _mods_for(&"all_dmg", 0.5)
	_expect_near(mul.get_field(&"all_dmg"), 1.5, "a MUL card of 0.5 is not +50%")
	var add: CardMods = _mods_for(&"thorns", 2.0)
	_expect_near(add.get_field(&"thorns"), 2.0, "an ADD card is not its own amount")
	var flag: CardMods = _mods_for(&"second_wind", 0.5)
	_expect(flag.flags.get(&"second_wind", false), "a FLAG_ADD card did not switch its flag on")
	_expect_near(flag.get_field(&"second_wind"), 0.5, "a FLAG_ADD card lost its amount")
	_expect_near(add.get_field(&"all_dmg"), 1.0, "an untouched field is not neutral")
	# CUSTOM overwrites with the card's own number: siegeShot's multiplier is not 1 + n
	var custom: CardMods = _mods_for(&"cannon_boss", 2.0)
	_expect_near(custom.get_field(&"cannon_boss"), 2.0, "a CUSTOM card was combined as a multiplier")


# --- the deck ---------------------------------------------------------------------------

func _check_deck() -> void:
	var card_a := _probe_card(&"archer_dmg", 0.2)
	card_a.id = &"probeA"
	var card_b := _probe_card(&"loot", 0.1)
	card_b.id = &"probeB"
	var cards: Dictionary = {&"probeA": card_a, &"probeB": card_b}
	var one: CardMods = CardMods.from_counts({&"probeA": 2, &"probeB": 1}, {}, cards, bal)
	var two: CardMods = CardMods.from_counts({&"probeA": 2, &"probeB": 1}, {}, cards, bal)
	var reversed: CardMods = CardMods.from_counts({&"probeB": 1, &"probeA": 2}, {}, cards, bal)
	for field in EffectFields.names():
		_expect_near(one.get_field(field), two.get_field(field), "%s differs between two builds of one deck" % field)
		_expect_near(one.get_field(field), reversed.get_field(field), "%s depends on the order the deck arrived in" % field)
	# two stacks are two stacks: the stored value is per stack (agents.md 1.4)
	_expect_near(one.get_field(&"archer_dmg"), 1.4, "two stacks of +20% is not +40%")
	# the level curve is the two stored numbers, not a third in code
	var low: CardMods = CardMods.from_counts({&"probeA": 1}, {}, cards, bal)
	var high: CardMods = CardMods.from_counts({&"probeA": 1}, {&"probeA": bal.level_max}, cards, bal)
	_expect_near(low.get_field(&"archer_dmg"), 1.2, "level 1 is not the card's l1")
	_expect_near(high.get_field(&"archer_dmg"), 1.2, "level 7 of a card with l7 == l1 is not its l7")
