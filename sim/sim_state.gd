class_name SimState
extends RefCounted
## The whole run as one plain object (ARCHITECTURE 7.1): typed arrays of records, a counter
## for ids, one event array, one generator. No Node, no signal, no clock.
##
## Everything in here is written by sim/ and read by render/ and ui/. The records are plain
## RefCounted objects, not Nodes, so the bench can build ten thousand of them headless.

## Where the run's tuning comes from. One resource, loaded once, frozen after boot (E3 owns
## the registry; until then sim.gd loads data/balance.tres directly).
var bal: Balance = null
var rng: SimRng = null
var mods: CardMods = null
var stats: SimStats = null
## The frozen registry the run reads content from (ARCHITECTURE 6.4). Set once at create, so
## a step never reloads anything and two runs of one seed see the same data.
var enemy_defs: Dictionary = {}
var tower_defs: Dictionary = {}
## The card table this run draws its offers from, copied out of the registry at create.
var card_defs: Dictionary = {}
## The pad ring this run builds on, copied out of its PadDef at create.
var pad_ring: Array = []

# --- the run definition (E4, ARCHITECTURE 5.10) ---
# The three resources the run was built from. They are read-only content; the numbers the
# step needs are copied out below, so a step reads an int and the state stays serialisable.
var run_def: RunDef = null
var threat_def: ThreatDef = null
var boss_def: BossDef = null
## The threat tier's health-equivalent multiplier, copied from its ThreatDef (M_t).
var m_t: float = 1.0
## Everything else the tier changes, resolved from the same ThreatDef at create (ThreatMods).
## Neutral until a tier states a modifier, so a run with none reads 1.0 and nothing moves.
var threat: ThreatMods = null
## The last deaths on the field, newest at `corpse_head - 1` (a ring): where, what kind, and
## whether the body is still there to raise. Sized once at create from Balance.corpse_memory.
var corpse_x: Array[float] = []
var corpse_y: Array[float] = []
var corpse_kind: Array[StringName] = []
var corpse_live: Array[bool] = []
var corpse_head: int = 0
## Set when the final boss spawns, from its Mechanic (Behaviours.dress_boss): sappers that come
## in pairs (the extra bodies a spawn of a tower-hunting kind brings).
var pair_extra: int = 0
## True while the final boss on the field drains the castle (Mechanic.DRAIN).
var drain_on: bool = false
## True while the final boss on the field has an aura (Mechanic.AURA).
var aura_on: bool = false
## The loadout power index the run started with (sim/power_index.gd); `m_t` already carries it.
var pi: float = 1.0
## The run's structure: the last wave, the waves a mini boss arrives on, the boss wave and
## the waves a card offer follows. Copied from the RunDef at create.
var waves_total: int = 0
var mini_boss_waves: Array[int] = []
var boss_wave: int = 0
var offer_waves: Array[int] = []
## Which offer may draw outside the deck, 1 based, 0 for none (RunDef.wild_offer).
var wild_offer: int = 0
## The last wave whose log row was written, so a card offer that pauses the run at a wave
## boundary cannot log the same wave twice when it resumes.
var wave_logged: int = -1

# --- identity (ARCHITECTURE 7.1) ---
var run_id: StringName = &""
var threat_tier: int = 0
var seed_value: int = 0
var difficulty: StringName = &"normal"
var over: bool = false
var over_logged: bool = false
var outcome: StringName = &""
var cheated: bool = false

# --- time ---
var t: float = 0.0
var wave: int = 0
var wave_timer: float = 0.0
var spawn_left: int = 0
var spawn_timer: float = 0.0

# --- the player and the castle ---
var player: SimState.PlayerState = null
var base_hp: float = 0.0
var base_max: float = 0.0
var castle_level: int = 1

# --- entities ---
var enemies: Array = []
var drops: Array = []
var shots: Array = []
var buildings: Array = []
var pads: Array = []
var helpers: Array = []
var props: Array = []
var solids: Array = []

# --- economy ---
var tower_mult: float = 1.0
## Coin Blade's charge: how many coins the hero has picked up inside the card's window, and
## how long the window has left (T8.1). Two numbers instead of a list, so a step allocates
## nothing and the run still serialises.
var coin_charge: float = 0.0
var coin_charge_t: float = 0.0
## Second Wind fires once a run; this is the "once".
var second_wind_used: bool = false
## Arrow Slits' clock, and Longstride's.
var turret_t: float = 0.0
var dash_t: float = 0.0
## The hero's level, 1 to Balance.level_max. T9.1 raises it; the weapon multiplier and its cap
## are already here so a levelled hero does not change this file (T8.1).
var hero_level: int = 1
## The hero record the run plays (T9.1). Its level 4 passive and level 7 active are read from
## here; `hero_level` is the level that unlocks them.
var hero: HeroDef = null
## Seconds since the hero's own repeating mechanic last fired (the Tinker's repair pulse, the
## Bannerlord's banner). A hero has one signature, so one clock is enough.
var hero_timer: float = 0.0
## Seconds the Bannerlord's banner is still flying, 0 when it is not.
var hero_banner_t: float = 0.0
## Charges left per tool id, filled from data/tools at create and never refilled inside a run:
## a tool is bought a few times and the count resets with the next run (T10.1).
var tool_charges: Dictionary = {}
## Seconds left on each tool's own timer, ticked on the step by `Tools.tick` (T10.1).
var tool_timers: Dictionary = {}
## The tools this run may buy, copied at create like the enemy defs, so a step reads a record.
var tool_defs: Dictionary = {}
## True when the run was handed a short list of tools instead of all of them. A bench case that
## isolates one tool sets it, and the autopilot then buys that tool before pads, because the case
## is measuring the tool; a run given everything (the game, a card case) buys tools last.
var tools_explicit: bool = false
## True when the bench player presses a tool only at a moment the press would do what the tool
## says it does (`Tools.would_land`). A case that measures a tool's effect sets it, because a
## positional instant spent on an empty field is a charge with nothing to show for it; a case
## that measures a tool's price leaves it off, so the price band still reads the press a player
## makes the moment the charge is affordable (T10.2).
var tools_useful: bool = false
## Seconds left on a truce: while it runs no wave spawns and no enemy swings at the castle.
var truce_t: float = 0.0
## The barricades standing right now, each `{solid, left}`: the solid is also in `solids`, so
## every body avoids it through the one collision path, and `Tools.tick` takes it back out.
var tool_solids: Array = []
## Kills this run has credited to the player's side, for the Necromancer's skeletons.
var hero_kills: int = 0
var transfer_acc: float = 0.0
var helper_levels: Dictionary = {}
var built: int = 0
var pad_dwell_id: int = -1
var pad_dwell: float = 0.0

# --- loadout (E4: the deck, the counts, and the offer sheet) ---
var deck: Array = []
## Every card the player owns, deck or not. Only the run's wild offer reads it (Cards.draw).
var owned: Array = []
## How many stacks of each card the run holds, keyed by card id: the deck's copies plus
## everything the offers added. This is what the mods are built from.
var card_counts: Dictionary = {}
## How many stacks of each card the run picked out of an offer, which is the "not taken yet"
## test the draw uses (bible 3.13). The deck's own copies are not in here.
var card_picks: Dictionary = {}
## The level each card sits at, from the profile; it weights the draw and scales the effects.
var card_levels: Dictionary = {}
## The offer sheet, flat so it serialises with the rest of the state: whether it is open,
## which cards it holds, which wave it followed, how many times it was rerolled, and how far
## through the run's offer_waves the run has got.
var offer_active: bool = false
var offer_cards: Array[StringName] = []
var offer_wave: int = 0
var offer_rerolls: int = 0
var offer_index: int = 0

# --- diagnostics ---
var events: Array = []
var next_id_counter: int = 1

# --- no allocation per tick ---------------------------------------------------------
# A run is 60 steps a second on a mid-range phone, so a steady state must not allocate.
# Dead entity records go on a free list and are reset when they come back out, entity arrays
# are compacted in place, and the three scratch dictionaries the helper pass needs are held
# here and cleared instead of rebuilt.
var enemy_free: Array = []
var drop_free: Array = []
var shot_free: Array = []
var scratch_reserved: Dictionary = {}
var scratch_load: Dictionary = {}
var scratch_dogs: Dictionary = {}
var sort_scratch: Array = []
## One reusable point for the helper walk's goal (SimState.PointState).
var scratch_goal: SimState.PointState = null


## A blank enemy record, from the free list when there is one.
func acquire_enemy() -> SimState.EnemyState:
	if enemy_free.is_empty():
		return SimState.EnemyState.new()
	var e: SimState.EnemyState = enemy_free.pop_back()
	e.reset()
	return e


func release_enemy(e: SimState.EnemyState) -> void:
	e.dead = true
	enemy_free.append(e)


func acquire_drop() -> SimState.DropState:
	if drop_free.is_empty():
		return SimState.DropState.new()
	var c: SimState.DropState = drop_free.pop_back()
	c.reset()
	return c


func release_drop(c: SimState.DropState) -> void:
	c.taken = true
	drop_free.append(c)


func acquire_shot() -> SimState.ShotState:
	if shot_free.is_empty():
		return SimState.ShotState.new()
	var s: SimState.ShotState = shot_free.pop_back()
	s.reset()
	return s


func release_shot(s: SimState.ShotState) -> void:
	s.done = true
	shot_free.append(s)


## The player: where it is, what it holds, which weapon it last used.
class PlayerState extends RefCounted:
	var x: float = 0.0
	var y: float = 0.0
	var coins: float = 0.0
	var sword_dmg: float = 0.0
	var bow_dmg: float = 0.0
	var speed: float = 0.0
	var cd: float = 0.0
	var moving: bool = false
	var face_x: float = 0.0
	var face_y: float = 1.0
	var weapon: StringName = &"sword"
	var attack_t: float = 0.0
	var target = null
	## Where a tap sent the hero (T6.5). A tap on a plot sets this, the walk steers to it while
	## the stick is idle, and arriving clears it. It is plain state, so a run that carries one
	## still serialises (D4) and the step still allocates nothing.
	var goal_active: bool = false
	var goal_x: float = 0.0
	var goal_y: float = 0.0
	## The hero this run plays and the weapon shape it gave the player (T9.1). The two reaches
	## and the two cooldowns come from the HeroDef's weapon resources, so a second hero is data
	## and not a branch in the step.
	var hero_id: StringName = &""
	var sword_range: float = 0.0
	var bow_range: float = 0.0
	var sword_cd: float = 0.0
	var bow_cd: float = 0.0
	## Tiles a sword hit also reaches, from the hero's sword (0 for a single target sword).
	var cleave_radius: float = 0.0
	## Extra tiles the magnet pulls from, from the HeroDef.
	var magnet_radius: float = 0.0
	## Seconds until the level 7 active can fire again, and the multiplier the next slash
	## carries after a dash active.
	var active_cd: float = 0.0
	var boost: float = 0.0
	## Flasks thrown this run, for the Alchemist's potion cycle.
	var flask_n: int = 0


## One enemy on the field.
class EnemyState extends RefCounted:
	var id: int = 0
	var kind: StringName = &""
	var x: float = 0.0
	var y: float = 0.0
	var fly: float = 0.0
	var cast: float = 0.0
	var healed: float = 0.0
	var hp: float = 0.0
	var max_hp: float = 0.0
	var speed: float = 0.0
	var value: float = 0.0
	var dmg: float = 0.0
	var atk_rate: float = 0.0
	var atk: float = 0.0
	## Seconds this enemy has stood at the gate with a truce on it, so a truce is read as swings
	## the castle did not take rather than as a clock (T10.2). Kept apart from `atk` on purpose:
	## a truce must not move when the next real swing lands.
	var held: float = 0.0
	var r: float = 0.0
	var boss: bool = false
	## True for the wave-20 boss, the run's win condition; a mini boss is `boss` only.
	var final: bool = false
	var dead: bool = false
	var attacking: bool = false
	var lunge: float = 0.0
	var hit: float = 0.0
	## Knockback left to deliver, in tiles, shoved away from the castle (Balance.enemy_knockback).
	var kick: float = 0.0
	## Behaviour read from the enemy's data row at spawn, so the systems branch on a field,
	## never on a kind id (agents.md 1.2).
	var casts_heal: bool = false
	## Flat armour, from the kind's row, cut on a hit by the card fields that pierce, strip or
	## reduce it (T8.1). `strip` is the points Shatter Shell takes off while `strip_t` runs.
	var armour: float = 0.0
	var strip: float = 0.0
	var strip_t: float = 0.0
	## Seconds left frozen: a frozen enemy does not move at all (the Alchemist's potion, T9.2).
	var freeze_t: float = 0.0
	## The Falconer's mark: a damage multiplier on this enemy while `mark_t` runs (T9.2).
	var mark: float = 1.0
	var mark_t: float = 0.0
	## Suppressing Fire: the slow a hit left behind, and how long it has left. The amount is
	## stored on the record so the field is read once, where the hit lands.
	var slow: float = 0.0
	var slow_t: float = 0.0
	## Mortar Emplacement: damage per second left by a cannon hit, and its timer.
	var burn_dps: float = 0.0
	var burn_t: float = 0.0
	## Damage taken multiplier from a card that marks the target rather than the hit
	## (Tremor Sense's burrow reveal). 1.0 is untouched.
	var vuln: float = 1.0
	## True for a burrowed enemy, which is on the field but not visible or hittable until a
	## reveal card or a watchtower finds it (T8.1; the behaviour itself is T11.1).
	var submerged: bool = false
	## The kind's own marker, so `undead_dmg` reads a field instead of a kind id.
	var undead: bool = false
	## True for the tier's elite escort (Modifier.ELITE): a body on the field that is worth
	## nothing extra to the run's rules and reads as elite to the renderer.
	var elite: bool = false
	## Behaviour numbers copied from the kind's `Behaviour` rows at spawn (Behaviours.dress). Zero
	## is neutral: the share of castle damage this enemy heals back (leech), and the speed
	## factor a slow cannot take it below (slow_immune).
	var leech: float = 0.0
	var slow_floor: float = 0.0
	## True when the enemy walks (or flies) to the nearest building and hits that, not the castle.
	var hunts_tower: bool = false
	## Boss mechanics beyond the behaviours it shares: `shield` is the damage multiplier while a
	## shieldbearer lives (0 is none), `strongest` picks the highest level tower, `dive_spawn` is
	## how many harpies a landing brings, `drain` the share of all castle damage it heals,
	## `phase` the last phase entered (-1 none), and the base speed and damage the phases scale.
	var shield: float = 0.0
	var strongest: bool = false
	var dive_spawn: int = 0
	var drain: float = 0.0
	var phase: int = -1
	var base_speed: float = 0.0
	var base_dmg: float = 0.0
	## The Warlord's aura, on the boss: reach and the speed and damage bonuses it gives. On the
	## enemies it reaches: the multipliers it gave them this step (1.0 is none).
	var aura_r: float = 0.0
	var aura_sp_b: float = 0.0
	var aura_dm_b: float = 0.0
	var aura_sp: float = 1.0
	var aura_dm: float = 1.0
	## raise_dead: how often it raises, how far it reaches, the health share the raised stand
	## up with, how many it may raise in all (0 is no limit), how many it has, and the clock.
	## `raised` marks a body that was itself raised: it leaves no corpse, so a raise is not a loop.
	var rs_every: float = 0.0
	var rs_range: float = 0.0
	var rs_hp: float = 1.0
	var rs_cap: int = 0
	var rs_n: int = 0
	var rs_t: float = 0.0
	var raised: bool = false
	## disable_tower: how often it casts, how long a tower stays off, how many towers, how far it
	## reaches (0 is the whole field), and the clock to the next cast. Period 0 is no hex.
	var dis_every: float = 0.0
	var dis_for: float = 0.0
	var dis_n: int = 0
	var dis_range: float = 0.0
	var dis_t: float = 0.0
	## The burrow cycle (submerge): the period, the seconds under, and the clock to the next
	## change. A period of 0 is no cycle, which is also what a revealed burrower is left with.
	var sub_every: float = 0.0
	var sub_for: float = 0.0
	var sub_t: float = 0.0

	## Back to blank, for a record coming out of the free list.
	func reset() -> void:
		id = 0
		kind = &""
		x = 0.0
		y = 0.0
		fly = 0.0
		cast = 0.0
		healed = 0.0
		hp = 0.0
		max_hp = 0.0
		speed = 0.0
		value = 0.0
		dmg = 0.0
		atk_rate = 0.0
		atk = 0.0
		held = 0.0
		r = 0.0
		boss = false
		final = false
		dead = false
		attacking = false
		lunge = 0.0
		hit = 0.0
		casts_heal = false
		armour = 0.0
		strip = 0.0
		strip_t = 0.0
		slow = 0.0
		slow_t = 0.0
		freeze_t = 0.0
		mark = 1.0
		mark_t = 0.0
		burn_dps = 0.0
		burn_t = 0.0
		vuln = 1.0
		submerged = false
		undead = false
		elite = false
		leech = 0.0
		slow_floor = 0.0
		hunts_tower = false
		shield = 0.0
		strongest = false
		dive_spawn = 0
		drain = 0.0
		phase = -1
		base_speed = 0.0
		base_dmg = 0.0
		aura_r = 0.0
		aura_sp_b = 0.0
		aura_dm_b = 0.0
		aura_sp = 1.0
		aura_dm = 1.0
		rs_every = 0.0
		rs_range = 0.0
		rs_hp = 1.0
		rs_cap = 0
		rs_n = 0
		rs_t = 0.0
		raised = false
		dis_every = 0.0
		dis_for = 0.0
		dis_n = 0
		dis_range = 0.0
		dis_t = 0.0
		sub_every = 0.0
		sub_for = 0.0
		sub_t = 0.0


## A coin on the ground.
class DropState extends RefCounted:
	var id: int = 0
	var x: float = 0.0
	var y: float = 0.0
	var z: float = 0.0
	var vx: float = 0.0
	var vy: float = 0.0
	var vz: float = 0.0
	var worth: float = 0.0
	var age: float = 0.0
	var taken: bool = false

	func reset() -> void:
		id = 0
		x = 0.0
		y = 0.0
		z = 0.0
		vx = 0.0
		vy = 0.0
		vz = 0.0
		worth = 0.0
		age = 0.0
		taken = false


## A projectile in flight: a tower's arrow or ball, or the player's arrow.
class ShotState extends RefCounted:
	var id: int = 0
	var type: StringName = &""
	var x: float = 0.0
	var y: float = 0.0
	var z: float = 0.0
	var z0: float = 0.0
	var dist0: float = 0.0
	var target = null
	var tx: float = 0.0
	var ty: float = 0.0
	var tz: float = 0.0
	var speed: float = 0.0
	var dmg: float = 0.0
	var splash: float = 0.0
	var from = null
	var done: bool = false
	## The card field a hit from this shot is multiplied by (empty for the player's bow).
	var damage_mod: StringName = &""
	var boss_mod: StringName = &""
	## The kill source this hit is credited to: a tower's type, or bow for the player.
	var source: String = "bow"
	## Parabolic arc of the flight, higher for a cannonball.
	var arc: float = 0.0
	## The id the target had when the shot was fired, so a pooled enemy record cannot be
	## mistaken for the enemy this shot was aimed at.
	var target_id: int = -1
	## The potion this flask carries: 0 none, 1 a castle heal, 2 a freeze (Alchemist, T9.2).
	var potion: int = 0

	func reset() -> void:
		id = 0
		type = &""
		x = 0.0
		y = 0.0
		z = 0.0
		z0 = 0.0
		dist0 = 0.0
		target = null
		tx = 0.0
		ty = 0.0
		tz = 0.0
		speed = 0.0
		dmg = 0.0
		splash = 0.0
		from = null
		done = false
		damage_mod = &""
		boss_mod = &""
		source = "bow"
		arc = 0.0
		target_id = -1


## A built tower and the loot table next to it.
class BuildingState extends RefCounted:
	var id: int = 0
	var type: StringName = &""
	var x: float = 0.0
	var y: float = 0.0
	var tx: float = 0.0
	var ty: float = 0.0
	var cd: float = 0.0
	var table: float = 0.0
	var aim_x: float = 0.0
	var aim_y: float = 1.0
	var level: int = 0
	var base_cost: float = 0.0
	var start_level: int = 0
	var volley: int = 0
	## What the building can take from an enemy that attacks buildings (Balance.tower_hp).
	var hp: float = 0.0
	## Seconds left switched off by a hex (disable_tower): a disabled tower does not fire.
	var disabled_t: float = 0.0

	# Effective stats, written by BalanceMath.tower_stats_into when the level, the deck or
	# the forge multiplier change. Kept on the record so a step allocates nothing.
	var s_dmg: float = 0.0
	var s_range: float = 0.0
	var s_interval: float = 0.0
	var s_splash: float = 0.0
	var s_speed: float = 0.0
	var s_muzzle: float = 0.0
	var s_arc: float = 0.0
	var s_hits_flyers: bool = true
	var s_reveal: bool = false
	var s_damage_mod: StringName = &""
	var s_boss_mod: StringName = &""
	var s_arrow_rain: bool = false
	var s_sfx: StringName = &""
	var stats_dirty: bool = true


## A build plot, a repeatable pad or a tower's upgrade plot.
class PadState extends RefCounted:
	var id: int = 0
	## What finishing this plot does: build, upgrade, power, repair, forge, kennel or peon.
	var kind: StringName = &""
	## For a build plot, the tower it raises.
	var tower_type: StringName = &""
	## For a kennel or a hut, the helper it brings.
	var helper_kind: StringName = &""
	var x: float = 0.0
	var y: float = 0.0
	var cost: float = 0.0
	## The undiscounted price of this plot: what the cost floor is measured against, and what a
	## repeat's price compounds from (T8.1).
	var list_cost: float = 0.0
	var paid: float = 0.0
	var unlock: int = 0
	var repeat: bool = false
	## Price multiplier for every repeat of this plot, from its PadEntry.
	var repeat_cost_mult: float = 1.7
	var active: bool = false
	var done: bool = false
	var level: int = 0
	var cool: float = 0.0
	var building_id: int = -1
	var small: bool = false


## A dog or a peon.
class HelperState extends RefCounted:
	var id: int = 0
	var kind: StringName = &""
	var x: float = 0.0
	var y: float = 0.0
	var level: int = 0
	var carry: float = 0.0
	var mode: StringName = &"idle"
	var moving: bool = false
	var face_x: float = 0.0
	var face_y: float = 1.0
	var home_x: float = 0.0
	var home_y: float = 0.0
	var acc: float = 0.0
	var target_id: int = -1
	var atk_cd: float = 0.0
	var attack_t: float = 0.0
	var slot: int = 0
	var goal = null
	## Health for a helper that fights rather than carries (the Necromancer's skeletons, T9.2).
	var hp: float = 0.0
	var max_hp: float = 0.0
	## True for a peon a tool raised (Conscription, T10.2) rather than a hut: it counts against
	## `Balance.conscript_max`, which `Helpers.conscript` is the one place to enforce.
	var conscripted: bool = false


## A scenery item the simulation placed. The renderer draws it with that model, rotation
## and scale; nobody can walk through its solids.
class PropState extends RefCounted:
	var model: StringName = &""
	var x: float = 0.0
	var y: float = 0.0
	var rot: float = 0.0
	var scale: float = 1.0


## A bare point that can be pushed out of the castle: a walk's goal, which is not an entity.
class PointState extends RefCounted:
	var x: float = 0.0
	var y: float = 0.0


## A solid area: a circle of radius r, or a capsule along (hx, hy) thickened by r.
class SolidState extends RefCounted:
	var x: float = 0.0
	var y: float = 0.0
	var r: float = 0.0
	var hx: float = 0.0
	var hy: float = 0.0

	func has_axis() -> bool:
		return hx != 0.0 or hy != 0.0


# --- event helpers -------------------------------------------------------------------
# The simulation publishes data, never text: a float text carries its translation key and
# its numbers, and the HUD formats it. Nothing here is a player-visible string (agents.md 5).

## A number or a word that floats up from a point on the ground.
static func add_text(st: SimState, x: float, y: float, key: StringName, params: Dictionary, style: StringName) -> void:
	st.events.append({"type": &"text", "x": x, "y": y, "key": key, "params": params, "style": style})


## A sound request. The audio layer owns the event-to-sound map (T7.2).
static func add_sfx(st: SimState, name: StringName, x: float = NAN, y: float = NAN) -> void:
	st.events.append({"type": &"sfx", "name": name, "x": x, "y": y})


## The next entity id. One monotonic counter, never a pointer (ARCHITECTURE 7.2).
static func take_id(st: SimState) -> int:
	var id: int = st.next_id_counter
	st.next_id_counter += 1
	return id


## A fresh record of the given class, registered so a test can count allocations if it wants.
static func make(script_class: Variant) -> Variant:
	return script_class.new()
