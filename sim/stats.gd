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


func add_earned(source: String, amount: float) -> void:
	earned[source] = float(earned.get(source, 0.0)) + amount


func add_spent(source: String, amount: float) -> void:
	spent[source] = float(spent.get(source, 0.0)) + amount


func add_kill(source: String) -> void:
	kills[source] = float(kills.get(source, 0.0)) + 1.0


func add_spawn(kind: StringName) -> void:
	spawned += 1
	spawned_kind[kind] = int(spawned_kind.get(kind, 0)) + 1
