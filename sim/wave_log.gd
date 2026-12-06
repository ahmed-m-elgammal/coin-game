class_name WaveLog
extends RefCounted
## One snapshot per finished wave, in the shape the prototype wrote (port plan 1.4, T2.4).
##
## The prototype recomputed a wave's enemy stats to log them, which also rolled the speed
## jitter and so advanced the gameplay generator. The port uses hp_for_wave and
## value_for_wave, the pure halves, so logging cannot change a run (ARCHITECTURE 7.3).


static func log(st: SimState) -> void:
	var s: SimStats = st.stats
	var before: SimStats = s.last
	var row: Dictionary = {
		"wave": st.wave,
		"t": BalanceMath.js_round(st.t),
		"duration": BalanceMath.js_round(st.t - s.last_t),
		"base_hp": ceil(st.base_hp),
		"base_max": st.base_max,
		"coins_held": st.player.coins,
		"tables_loot": _tables_loot(st),
		"ground_coins": _ground_coins(st),
		"enemies_alive": st.enemies.size(),
		"enemy_hp": BalanceMath.hp_for_wave(st.bal, st.wave, st.difficulty, st.m_t),
		"enemy_value": BalanceMath.value_for_wave(st.bal, st.wave, st.difficulty),
		"earned": SimStats.diff(s.earned, before.earned),
		"spent": SimStats.diff(s.spent, before.spent),
		"kills": SimStats.diff(s.kills, before.kills),
		"base_damage": s.base_damage - before.base_damage,
		"spawned": s.spawned - before.spawned,
		"enemy_damage": s.enemy_damage - before.enemy_damage,
		"hits": s.hits - before.hits,
		"nonlethal_damage": s.nonlethal_damage - before.nonlethal_damage,
		"nonlethal_hits": s.nonlethal_hits - before.nonlethal_hits,
		"first_hit_damage": s.first_hit_damage - before.first_hit_damage,
		"first_hit_count": s.first_hit_count - before.first_hit_count,
		"keg_damage": s.keg_damage - before.keg_damage,
		"frozen": s.frozen - before.frozen,
		"barricade_blocks": s.barricade_blocks - before.barricade_blocks,
		"peons_raised": s.peons_raised - before.peons_raised,
		"swings_stopped": s.swings_stopped - before.swings_stopped,
		"boss_damage": s.boss_damage - before.boss_damage,
		"upgrades_bought": s.upgrades_bought - before.upgrades_bought,
		"spawned_kind": SimStats.diff(s.spawned_kind, before.spawned_kind),
		"bosses": s.bosses - before.bosses,
		"offers": s.offers - before.offers,
		"rerolls": s.rerolls - before.rerolls,
		"cards_taken": s.cards_taken - before.cards_taken,
		"towers": _towers(st),
		"tower_mult": st.tower_mult,
		"helpers": _helpers(st),
		"player": {
			"sword": st.player.sword_dmg * st.tower_mult,
			"bow": st.player.bow_dmg * st.tower_mult,
		},
		"pads": _pads(st),
		"cleave_multi": s.cleave_multi - before.cleave_multi,
		"arrows": s.arrows - before.arrows,
		"cards": _cards(st),
	}
	s.waves.append(row)
	s.last = s.snapshot()
	s.last_t = st.t


static func _tables_loot(st: SimState) -> float:
	var total: float = 0.0
	for b in st.buildings:
		total += b.table
	return total


static func _ground_coins(st: SimState) -> float:
	var total: float = 0.0
	for c in st.drops:
		total += c.worth
	return total


static func _towers(st: SimState) -> String:
	var parts: Array = []
	for b in st.buildings:
		parts.append("%s%d" % [String(b.type), b.level])
	return " ".join(parts)


static func _helpers(st: SimState) -> Dictionary:
	var out: Dictionary = {"dog": 0, "peon": 0}
	for h in st.helpers:
		out[String(h.kind)] = int(out.get(String(h.kind), 0)) + 1
	return out


static func _pads(st: SimState) -> String:
	var parts: Array = []
	for pad in st.pads:
		if pad.repeat and pad.kind != &"upgrade" and pad.level > 0:
			parts.append("%s%d" % [String(pad.kind), pad.level])
	return " ".join(parts)


## The cards held, compact. E8 fills it from the deck; a run with no cards logs nothing.
static func _cards(st: SimState) -> String:
	var parts: Array = []
	var ids: Array = st.card_counts.keys()
	ids.sort()
	for id in ids:
		parts.append("%s%d" % [String(id), int(st.card_counts[id])])
	return " ".join(parts)
