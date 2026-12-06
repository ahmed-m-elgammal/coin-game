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
## The five tools, one counter each, so a case can read what a bought charge did instead of what
## it cost (T10.2). Every one of them is 0 on a run that never bought the tool, which is the
## reference each tool's case is measured against.
##
## Enemies a Frost Flask held still: one per enemy inside the flask's radius when it went off.
var frozen: int = 0
## Body-steps a Barricade stood in the way of, counted where the horde meets the wall. A wall
## nobody walks into is a wall that did nothing, and this reads 0.
var barricade_blocks: int = 0
## Damage the Powder Keg's burst dealt to what it burst on, through the one damage path, so
## armour and kills are already accounted for in it.
var keg_damage: float = 0.0
## Peons a Conscription raised, past what the huts brought.
var peons_raised: int = 0
## Swings at the castle a Truce stopped: one per enemy, per swing it would have made while the
## gate was shut.
var swings_stopped: int = 0
## Damage that landed on an enemy, whatever dealt it, and the hits it took to land it. A card that
## multiplies all damage moves the average of the two, and the average is the statistic a wave
## total cannot show: once a wave's enemies die anyway, the damage a wave takes stops rising at the
## health they brought (T8.3, bloodPact).
var enemy_damage: float = 0.0
var hits: int = 0
## The same two numbers over the hits that did not kill what they landed on. A killing hit carries
## whatever the enemy had left rather than the damage it was dealt, so overkill sits inside the
## plain average and pulls it towards 1.00 the smaller the horde is; a hit that leaves its target
## standing carries the multiplier and nothing else (T8.3, bloodPact).
var nonlethal_damage: float = 0.0
var nonlethal_hits: int = 0
## The same again over the hits that landed on an enemy still at full health, which is the one set
## the multiplier cannot reshape: it is every enemy the wave spawned, whatever killed it and
## however fast, so the card and the reference are averaged over the same kinds of enemy. Every
## other average is taken over whoever survived, and the card's own damage decides who that is
## (T8.3, bloodPact).
var first_hit_damage: float = 0.0
var first_hit_count: int = 0
## Upgrade plots the run completed, so a card that changes what an upgrade costs is read against
## what it paid for one and against how many it could buy (T8.3, foundations).
var upgrades_bought: int = 0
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
	s.frozen = frozen
	s.barricade_blocks = barricade_blocks
	s.keg_damage = keg_damage
	s.peons_raised = peons_raised
	s.swings_stopped = swings_stopped
	s.enemy_damage = enemy_damage
	s.hits = hits
	s.nonlethal_damage = nonlethal_damage
	s.nonlethal_hits = nonlethal_hits
	s.first_hit_damage = first_hit_damage
	s.first_hit_count = first_hit_count
	s.upgrades_bought = upgrades_bought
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
