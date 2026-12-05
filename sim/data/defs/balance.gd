class_name Balance
extends Resource
## The curves, caps and layout numbers of one run, as data (agents.md section 1).
##
## Generated from the prototype's config.ts by tools/reference/gen_balance.ts, so no value
## here is retyped by hand; edit the generator or data/balance.tres, never a copy. The first
## block is the port's field set, which the systems already read. The second block is the
## schema fields of docs/ARCHITECTURE.md 5.1 that E4 to E13 will read, kept here now so the
## schema is complete and a designer sees the whole balance in one inspector.
##
## Content is not in this file: enemies, towers, pads, cards, heroes, bosses, tools, threats
## and runs are their own resources under data/. The typed tables at the bottom are the
## clearing's scenery and the difficulty curves, which are balance, not content.

@export var schema_version: int = 1
@export var sim_hz: int = 60
@export var waves_per_run: int = 20
@export var world_size: float = 120
@export var world_play_radius: float = 17
@export var world_spawn_radius: float = 19.5
@export var world_forest_radius: float = 18.5
@export var world_clearing_radius: float = 6.2
@export var base_x: float = 60
@export var base_y: float = 60
@export var base_half: float = 1.1
@export var castle_half: float = 1.46
@export var player_radius: float = 0.25
@export var castle_block_pad: float = 0.15
@export var castle_corner_pad: float = 0.55
@export var player_start_x: float = 60
@export var player_start_y: float = 63.9
@export var player_speed: float = 4.4
@export var sword_dmg: float = 2
@export var sword_range: float = 1.5
@export var sword_cd: float = 0.35
@export var bow_dmg: float = 1
@export var bow_range: float = 5
@export var bow_cd: float = 0.55
@export var bow_speed: float = 13
@export var player_power_mult: float = 1.4
@export var player_magnet_range: float = 1.8
@export var player_pickup_range: float = 0.35
@export var player_pad_delay: float = 0.4
## How close a tap-to-build walk stops to the middle of the plot it is walking to. Inside the
## plot's own stand radius, so the standing rule takes over as the hero arrives (T6.5).
@export var pad_tap_stop_radius: float = 0.3
@export var base_hp: float = 60
@export var wave_first_delay: float = 5
@export var wave_interval: float = 40
@export var wave_break_time: float = 8
@export var boss_every: int = 5
@export var boss_hp_mult: float = 6
@export var count_base: float = 4
@export var count_per_wave: float = 2
## The normal enemy count of the opening waves, one entry per wave from wave 1, before the
## difficulty's own count multiplier; 0 or a wave past the table comes off the curve. It is a
## table and not a curve because the opening is the one place a new player has nothing built
## yet, and the curve cannot be moved there without moving every wave after it (bible 1.6).
@export var opening_counts: Array[int] = []
@export var wave_spawn_window: float = 13
@export var wave_spawn_min_gap: float = 0.25
@export var shaman_every: float = 3.2
@export var shaman_pct: float = 0.18
@export var shaman_range: float = 2.8
@export var shaman_first_cast: float = 1.5
@export var hp_growth_break_1: int = 15
@export var hp_growth_break_2: int = 30
@export var enemy_speed_base: float = 0.9
@export var enemy_speed_per_wave: float = 0.035
@export var enemy_speed_wave_cap: float = 0.7
@export var enemy_speed_jitter_base: float = 0.9
@export var enemy_speed_jitter: float = 0.25
@export var boss_speed_mult: float = 0.6
@export var boss_damage: float = 3
@export var boss_atk_rate: float = 1.5
@export var boss_radius: float = 0.55
@export var boss_value_mult: float = 10
@export var enemy_atk_rate: float = 2
@export var hp_base: float = 3
@export var pi_exponent: float = 0.7
## The loadout power index shares (bible 3.2): the archer, cannon and hero shares of kills, and
## how much of the cannon's splash counts. Read by `PowerIndex` only; V3 holds the shares to 1.
@export var pi_weight_archer: float = 0.65
@export var pi_weight_cannon: float = 0.15
@export var pi_weight_hero: float = 0.20
@export var pi_splash_share: float = 0.5
@export var loot_hp_base: float = 3
@export var loot_growth: float = 1.15
@export var loot_flat_growth: float = 1.12
@export var loot_flat_after: int = 25
@export var loot_exponent: float = 0.8
@export var min_value: int = 2
@export var tower_castle_margin: float = 1.5
@export var tower_max_level: int = 7
## What a tower can take from the enemies that attack buildings (a sapper, a diving harpy),
## and how close one of them stands to hit it. Nothing at tier 0 attacks a building.
@export var tower_hp: float = 40
## How many recent deaths the field remembers for a raise_dead enemy to pick from.
@export var corpse_memory: int = 16
@export var tower_contact: float = 0.9
@export var tower_start_level_mid_cost: float = 120
@export var tower_start_level_high_cost: float = 850
@export var tower_upgrade_cost_base: float = 0.6
@export var tower_upgrade_cost_min: float = 15
@export var tower_upgrade_cost_growth: float = 1.6
@export var tower_dmg_mult: float = 1.35
@export var tower_range_add: float = 0.3
@export var tower_cd_mult: float = 0.92
@export var tower_initial_cd: float = 0.8
@export var tower_table_offset_x: float = 0.05
@export var tower_table_offset_y: float = 1.05
@export var tower_table_pickup_radius: float = 0.9
@export var tower_upgrade_pad_radius_min: float = 1.15
@export var tower_upgrade_pad_radius_mid: float = 1.4
@export var tower_upgrade_pad_radius_max: float = 1.7
@export var tower_upgrade_pad_angles: int = 16
@export var tower_upgrade_pad_angle_offset: float = 2.356194490192345
@export var tower_upgrade_fallback_x: float = -1.15
@export var tower_upgrade_fallback_y: float = 0.6
@export var pad_radius: float = 1.25
@export var pad_table_radius: float = 0.95
@export var pad_kennel_radius: float = 1.1
@export var pad_peon_radius: float = 1.2
@export var pad_upgrade_radius: float = 1.05
@export var pad_small_stand_radius: float = 0.6
@export var pad_stand_radius: float = 0.85
@export var pad_cool_upgrade: float = 1
@export var pad_cool_repeat: float = 1.2
@export var pad_cool_upgrade_pad: float = 1.5
@export var repair_hp_add: float = 5
@export var castle_level_max: int = 5
@export var forge_mult: float = 1.25
@export var repeat_cost_mult: float = 1.7
@export var repeat_cost_mult_forge: float = 1.5
@export var prop_tries: int = 20
@export var prop_keep_player: float = 1.2
@export var prop_keep_pad_tower: float = 3.1
@export var prop_keep_pad_other: float = 1.5
@export var prop_keep_dog: float = 1.4
@export var prop_keep_peon: float = 1.5
@export var prop_min_gap: float = 0.75
@export var prop_min_reach: float = 0.3
@export var drop_scatter_max: int = 6
@export var drop_scatter_speed_min: float = 0.8
@export var drop_scatter_speed_max: float = 2
@export var drop_lift_min: float = 3
@export var drop_lift_max: float = 5
@export var drop_gravity: float = 18
@export var drop_spawn_z: float = 0.4
@export var drop_rest_z: float = 0.05
@export var drop_rest_age: float = 0.25
@export var drop_roll_out_radius: float = 0.15
@export var enemy_atk_initial: float = 0.5
@export var enemy_avoid_scale: float = 0.8
@export var enemy_castle_pad: float = 0.05
@export var enemy_moat_radius_add: float = 1.8
@export var dog_count_max: int = 6
@export var dog_speed_base: float = 4.8
@export var dog_speed_step: float = 0.3
@export var dog_capacity_base: float = 6
@export var dog_capacity_step: float = 3
@export var dog_dmg_base: float = 1.5
@export var dog_dmg_step: float = 1.4
@export var dog_atk_cd: float = 0.6
@export var dog_aggro_range: float = 3.5
@export var dog_hunt_range: float = 9
@export var dog_home_offset_x: float = 1.1
@export var peon_count_max: int = 8
@export var peon_speed_base: float = 4.4
@export var peon_speed_step: float = 0.3
@export var peon_capacity_level: float = 15
@export var peon_capacity_quad: float = 0.15
@export var peon_table_rate_base: float = 25
@export var peon_table_rate_step: float = 10
@export var peon_home_offset_x: float = -1.1
@export var helper_radius_dog: float = 0.22
@export var helper_radius_peon: float = 0.24
@export var helper_pickup_range: float = 0.3
@export var helper_table_range: float = 0.6
@export var helper_deliver_range: float = 0.7
@export var helper_follow_dist: float = 1.4
@export var helper_player_radius: float = 0.28
@export var building_radius: float = 0.5
@export var kennel_home_radius: float = 0.4
@export var hut_home_radius: float = 0.55
@export var enemy_hit_flash: float = 0.12
## How far a hit that does not kill shoves a walking enemy back along its path, in tiles. It is
## delivered over `enemy_hit_flash` seconds, so the shove and the flash are one beat. 0.0 is no
## knockback, which is the prototype's behaviour and the default (agents.md 2.2, DECISIONS.md).
## Bosses are not shoved. V3 holds it to 0..0.6 tiles.
@export var enemy_knockback: float = 0.0
## How close the run's camera is: 1.0 is the whole view the prototype frames, 1.4 shows about
## 70% of it with the hero 40% larger. Render only: no simulation function reads it, so it has no
## bench case (agents.md 2.2 step 5 has nothing to measure). V3 holds it to 0.8..2.5.
@export var run_camera_zoom: float = 1.0
## Hit feel, render only (no simulation function reads these, so no bench case; agents.md 2.2).
## With "reduce flashing" on, a hit paints a warm tint at this strength (0..1) instead of the
## white pop, so a hit still reads without a bright pulse. V3 holds it to 0..0.6.
@export var hit_tint_strength: float = 0.3
## Camera shake: trauma (0..1) added by a castle hit and by a boss death, how fast it drains per
## second, and the farthest the view moves at full trauma, in world units of the view. The
## offset is trauma squared, so small hits are quiet. V3 holds the adds to 0..1, the decay to
## 0.2..5 and the reach to 0..1.
@export var shake_castle_hit: float = 0.35
@export var shake_boss_death: float = 0.7
@export var shake_decay: float = 1.8
@export var shake_reach: float = 0.35
@export var enemy_heal_flash: float = 0.45
@export var enemy_lunge_cast: float = 0.6
@export var enemy_lunge_attack: float = 0.25
@export var wolf_wave_step: float = 0.03
@export var whirlwind_reach_pad: float = 0.3
@export var player_body_radius: float = 0.3
@export var player_sword_anim: float = 0.18
@export var player_bow_anim: float = 0.3
@export var player_shot_z: float = 0.75
@export var player_shot_arc: float = 0.4
@export var shot_target_z: float = 0.4
@export var magnet_pull_rate: float = 10
@export var magnet_min_dist: float = 0.2
@export var transfer_table_base: float = 20
@export var transfer_table_mult: float = 2.5
@export var transfer_pad_base: float = 15
@export var transfer_pad_mult: float = 1.6
@export var pierce_radius: float = 1.4
@export var arrow_rain_every: int = 4
## The volley a deck with no Arrow Rain still fires: every `arrow_rain_every` shots an archer
## tower fires this many arrows instead of one. It is the floor the tower's own numbers assume,
## so a run that holds no card is not worse than the tower was tuned to be.
@export var arrow_rain_baseline_shots: int = 2
@export var drop_castle_pad: float = 0.2
@export var coin_claim_age: float = 0.4
@export var dog_per_enemy: int = 2
@export var dog_reach_pad: float = 0.35
@export var dog_attack_anim: float = 0.2
@export var dog_follow_offset: float = 2.5
@export var dog_follow_spread: float = 0.55
@export var dog_follow_radius: float = 1.1
@export var dog_follow_slot_step: float = 0.15
@export var peon_score_dist: float = 0.5
@export var peon_idle_offset: float = 2.5
@export var peon_idle_spread: float = 0.35
@export var peon_idle_y: float = 0.8
@export var peon_idle_y_step: float = 0.3
@export var peon_spot_spread: float = 0.3
@export var peon_spot_y: float = 0.45
@export var helper_goal_pad: float = 0.25
@export var helper_body_pad: float = 0.2
@export var helper_spawn_offset_x: float = 0.4
@export var helper_spawn_offset_y: float = 0.7
@export var helper_deliver_flies: int = 10
@export var tower_upgrade_pad_play_margin: float = 1
@export var tower_upgrade_pad_base_margin: float = 0.75
@export var hand_size: int = 3
## Cards in a saved deck (docs/META.md 4). Read by `Loadout.check_deck` only.
@export var deck_size: int = 8
## Quests a day offers (docs/META.md 7). Read by `Quests.pick` only.
@export var daily_quest_count: int = 3
@export var reroll_base: int = 5
@export var reroll_mult: float = 1.5
## How long the card sheet waits before it takes the left card for the player (T6.2). The
## fight is paused behind the sheet, so this is a safety valve and not a rules change.
@export var offer_auto_pick_seconds: float = 12.0

# --- schema fields (docs/ARCHITECTURE.md 5.1) ------------------------------------------
## A run always starts at wave 1; these are the waves the run structure cares about.
@export var mini_boss_waves: Array[int] = [5, 10, 15]
@export var boss_wave: int = 20
@export var mini_boss_hp_mult: float = 3.0
## Card offers: six per run.
@export var offer_waves: Array[int] = [3, 6, 9, 12, 15, 18]
## The single-exponent growth of 5.1. The sim reads the per-difficulty Difficulty rows below
## instead, because the prototype splits the curve into three segments; this is the normal
## difficulty's first segment, kept so the documented formula still resolves.
@export var hp_growth: float = 1.21
## The normal difficulty's wave-count multiplier, for the same reason.
@export var count_mult: float = 1.4
@export var loot_mult_tier0: float = 0.9
## Tiers 1 and up (bible 5.1).
@export var loot_mult_tiered: float = 0.81
## {common: 55, rare: 35, epic: 10}, the draw weights.
@export var rarity_weight: Dictionary = {"common": 55, "rare": 35, "epic": 10}
## Card levels: m(l) = 1 + level_step * (l - 1), so level 7 is x1.6.
@export var level_max: int = 7
@export var level_step: float = 0.10
## A level 4 card draws this much more often.
@export var level4_draw_weight: float = 1.5
@export var hero_passive_level: int = 4
@export var hero_active_level: int = 7
## Seconds; the only combat button.
@export var active_cooldown: float = 20.0
## The share of the sword hit a hero's own cleave deals to the enemies around the target.
@export var hero_cleave_share: float = 0.5
## The Falconer's familiar: how fast it flies, how close it has to be to strike, and how long a
## mark it leaves lasts (T9.2). Its damage and its mark come from the hero's signature.
@export var falcon_speed: float = 6.0
@export var falcon_reach: float = 0.9
@export var falcon_mark_seconds: float = 3.0
## The Necromancer's raised skeletons: how fast they walk (T9.2). Their health and damage are
## the hero's signature.
@export var skeleton_speed: float = 4.0
## How much closer than touching an enemy has to be before it stops and swings at a helper that
## fights (T9.3): the enemy's radius plus the helper's plus this pad. A skeleton walks at what it
## fights, so contact is the normal case and the pad only decides who swings first.
@export var enemy_helper_pad: float = 0.12
## Level-up gold: 1 to 2, 2 to 3, ... 6 to 7.
@export var gold_steps: Array[int] = [10, 30, 80, 200, 500, 1000]
## Copies to level a card of each rarity; the sums are 92, 53 and 30.
@export var copies_common: Array[int] = [2, 4, 8, 14, 24, 40]
@export var copies_rare: Array[int] = [1, 2, 4, 8, 14, 24]
@export var copies_epic: Array[int] = [1, 1, 2, 4, 8, 14]
@export var gold_per_wave: int = 8
@export var gold_tier_step: float = 0.15
@export var gold_boss: int = 60
@export var gold_first_clear: int = 40
@export var copies_base: int = 4
@export var copies_per_wave: float = 0.75
@export var copies_boss: int = 6
## Share of the run's copies that go to the deck; the rest are random owned cards.
@export var deck_copy_share: float = 0.6
## Next run's gold after a loss.
@export var loss_gold_bonus: float = 1.5
## The stack allowance by rarity: common, rare, epic (bible 3.2, checked by V6).
@export var max_stacks_by_rarity: Array[int] = [3, 2, 1]
## The band a tool's charges together must land in, as a share of a tier 0 run's income
## (ARCHITECTURE 5.9, checked by V13 and asserted by the bench).
@export var tool_price_share_min: float = 0.035
@export var tool_price_share_max: float = 0.07
## How far a Powder Keg's blast reaches, in tiles. The tool's own data carries the damage; a
## blast has no field for a radius, so the radius is one number for every keg (T10.2).
@export var tool_blast_radius: float = 3.2
## The most peons a run's Conscription charges can raise, added together.
@export var conscript_max: int = 6
## Device feel: the two haptic lengths, in milliseconds (T6.5). Light for a tap, heavy for
## the castle taking damage or a boss going down.
@export var haptic_ms_tap: int = 30
@export var haptic_ms_heavy: int = 60

# --- card effect timers and thresholds (T8.1) ------------------------------------------
# The durations and thresholds the card fields need, so a card is a number and these stay
# data (agents.md 1.1). Each one is read by exactly one function, named in effect_fields.gd.
## How long a Suppressing Fire hit keeps its slow.
@export var slow_duration: float = 1.5
## How long a Mortar Emplacement impact keeps burning.
@export var burn_duration: float = 3.0
## How long a Shatter Shell hit keeps the armour stripped.
@export var armour_strip_duration: float = 4.0
## Hunter's Mark: the health share below which `execute_dmg` applies.
@export var execute_below: float = 0.3
## Berserk: the castle health share below which the hero's damage bonus applies.
@export var berserk_below: float = 0.5
## Second Wind: the castle health share that triggers the one heal of the run.
@export var second_wind_below: float = 0.2
## Coin Blade: how long a picked-up coin's damage charge lasts.
@export var coin_charge_seconds: float = 5.0
## Rally Cry: how close a tower has to be to the hero to take the aura.
@export var tower_aura_radius: float = 3.0
## Arrow Slits: how often the castle shoots, and how far it reaches.
@export var castle_turret_interval: float = 1.5
@export var castle_turret_radius: float = 3.0
## Compound: the interest cap a run starts with, before `interest_cap` adds to it.
@export var interest_cap_base: float = 50
## Twin Nock: what share of the shot each extra arrow carries.
@export var multi_shot_share: float = 0.65
## ChainPowder: every Nth cannon shot fires twice.
@export var chain_every: int = 4
## Longstride: how often the hero may dash.
@export var dash_interval: float = 6.0

# --- typed tables (docs/ARCHITECTURE.md 5.1, 5.2, 5.11) --------------------------------
## The multiplicative pile's ceilings.
@export var caps: Caps = null
## The mobile budget. Data applies max_fps and shadow_atlas_size at boot.
@export var perf: Perf = null
## One row per difficulty, keyed by id.
@export var difficulties: Array[Difficulty] = []
## The clearing's scenery groups.
@export var prop_kinds: Array[PropKind] = []
## The solids each scenery model occupies.
@export var prop_solids: Array[PropSolid] = []
