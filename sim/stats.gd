class_name SimStats
extends RefCounted
## The run's counters, accumulated since the first step (port plan 1.4, prototype stats.ts).
##
## The bench reads these, the wave log diffs them per wave, and nothing in the simulation
## branches on them. Keys are event sources, not content ids.

const EARN_SOURCES := ["ground", "table", "dog", "peon", "bonus"]
const KILL_SOURCES := ["sword", "bow", "archer", "cannon", "dog", "castle"]

var earned: Dictionary = {}
var spent: Dictionary = {}
var kills: Dictionary = {}
var base_damage: float = 0.0
var spawned: int = 0
var spawned_kind: Dictionary = {}
## Damage that landed on a boss, whatever dealt it. A card that multiplies cannon damage against
## bosses moves this and need not move the boss's death (T8.3).
var boss_damage: float = 0.0
## The same damage split by what dealt it, so a card can be read as a share of the whole rather
## than as a total (T8.3).
var boss_damage_src: Dictionary = {}
## Swings of the hero's slash that landed on more than one enemy. Cleave is invisible in kills,
## because the hero kills what is in front of it either way (T8.3).
var cleave_multi: int = 0
## Arrows a tower put in the air, one per shot spawned. A volley is what Arrow Rain adds, so this
## is the counter a card that fires more arrows moves (T8.3).
var arrows: int = 0
## The run's card sheet: how many offers it opened, how many it rerolled, how many cards it
## took, and how many bosses it killed (E4).
var offers: int = 0
var rerolls: int = 0
var cards_taken: int = 0
var bosses: int = 0
## True once the final boss is dead, which is the run's win condition.
var final_boss: bool = false
## One entry per finished wave; T2.4 owns the shape the bench writes out.
var waves: Array = []
## Counters as they stood when the current wave started, so a wave can be diffed.
var last: SimStats = null
var last_t: float = 0.0


func _init() -> void:
	for k in EARN_SOURCES:
		earned[k] = 0.0
	for k in KILL_SOURCES:
		kills[k] = 0.0
	spent = {}
	spawned_kind = {}


## A copy of the counters only, for the next wave's diff.
func snapshot() -> SimStats:
	var s := SimStats.new()
	s.earned = earned.duplicate()
	s.spent = spent.duplicate()
	s.kills = kills.duplicate()
	s.base_damage = base_damage
	s.spawned = spawned
	s.spawned_kind = spawned_kind.duplicate()
	s.arrows = arrows
	s.boss_damage = boss_damage
	s.boss_damage_src = boss_damage_src.duplicate()
	s.cleave_multi = cleave_multi
	s.offers = offers
	s.rerolls = rerolls
	s.cards_taken = cards_taken
	s.bosses = bosses
	s.final_boss = final_boss
	return s


## now minus before, dropping the keys that did not move.
static func diff(now: Dictionary, before: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in now:
		var d: float = float(now[k]) - float(before.get(k, 0.0))
		if d != 0.0:
			out[k] = d
	return out


func add_boss_damage(source: String, amount: float) -> void:
	boss_damage += amount
	boss_damage_src[source] = float(boss_damage_src.get(source, 0.0)) + amount


func add_earned(source: String, amount: float) -> void:
	earned[source] = float(earned.get(source, 0.0)) + amount


func add_spent(source: String, amount: float) -> void:
	spent[source] = float(spent.get(source, 0.0)) + amount


func add_kill(source: String) -> void:
	kills[source] = float(kills.get(source, 0.0)) + 1.0


func add_spawn(kind: StringName) -> void:
	spawned += 1
	spawned_kind[kind] = int(spawned_kind.get(kind, 0)) + 1
