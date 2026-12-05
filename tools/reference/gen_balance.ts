// Emits the E2 provisional balance resource and its class from the prototype's own
// config.ts, so no number in data/balance.tres is retyped by hand.
import * as fs from 'fs';
import {
  WORLD, BASE, BASE_HALF, CASTLE_HALF, PLAYER_RADIUS, PLAYER, BASE_HP, WAVES,
  ENEMY_KINDS, SHAMAN, DIFFICULTY, PAD_DEFS, TOWER_CASTLE_MARGIN, TOWER_UPGRADE,
  PROP_KINDS, PROP_SOLID, HELPERS, REPEAT_COST_MULT, REPEAT_COST_MULT_BY, FORGE_MULT, TOWER_STATS,
} from './proto-src/config';

type F = [string, 'float' | 'int' | 'Array', any];

const S: F[] = [
  ['schema_version', 'int', 1],
  ['sim_hz', 'int', 60],
  ['waves_per_run', 'int', 20],

  ['world_size', 'float', WORLD.size],
  ['world_play_radius', 'float', WORLD.playRadius],
  ['world_spawn_radius', 'float', WORLD.spawnRadius],
  ['world_forest_radius', 'float', WORLD.forestRadius],
  ['world_clearing_radius', 'float', WORLD.clearingRadius],
  ['base_x', 'float', BASE.x],
  ['base_y', 'float', BASE.y],
  ['base_half', 'float', BASE_HALF],
  ['castle_half', 'float', CASTLE_HALF],
  ['player_radius', 'float', PLAYER_RADIUS],
  ['castle_block_pad', 'float', 0.15],
  ['castle_corner_pad', 'float', 0.55],

  ['player_start_x', 'float', PLAYER.start.x],
  ['player_start_y', 'float', PLAYER.start.y],
  ['player_speed', 'float', PLAYER.speed],
  ['sword_dmg', 'float', PLAYER.sword.dmg],
  ['sword_range', 'float', PLAYER.sword.range],
  ['sword_cd', 'float', PLAYER.sword.cd],
  ['bow_dmg', 'float', PLAYER.bow.dmg],
  ['bow_range', 'float', PLAYER.bow.range],
  ['bow_cd', 'float', PLAYER.bow.cd],
  ['bow_speed', 'float', PLAYER.bow.speed],
  ['player_power_mult', 'float', PLAYER.powerMult],
  ['player_magnet_range', 'float', PLAYER.magnetRange],
  ['player_pickup_range', 'float', PLAYER.pickupRange],
  ['player_pad_delay', 'float', PLAYER.padDelay],
  ['base_hp', 'float', BASE_HP],

  ['wave_first_delay', 'float', WAVES.firstDelay],
  ['wave_interval', 'float', WAVES.interval],
  ['wave_break_time', 'float', WAVES.breakTime],
  ['boss_every', 'int', WAVES.bossEvery],
  ['boss_hp_mult', 'float', WAVES.bossHp],
  ['wave_count_base', 'float', 4],
  ['wave_count_per_wave', 'float', 2],
  ['wave_spawn_window', 'float', WAVES.spawnWindow],
  ['wave_spawn_min_gap', 'float', 0.25],

  ['shaman_every', 'float', SHAMAN.every],
  ['shaman_pct', 'float', SHAMAN.pct],
  ['shaman_range', 'float', SHAMAN.range],
  ['shaman_first_cast', 'float', SHAMAN.firstCast],

  ['hp_growth_break_1', 'int', 15],
  ['hp_growth_break_2', 'int', 30],
  ['enemy_speed_base', 'float', 0.9],
  ['enemy_speed_per_wave', 'float', 0.035],
  ['enemy_speed_wave_cap', 'float', 0.7],
  ['enemy_speed_jitter_base', 'float', 0.9],
  ['enemy_speed_jitter', 'float', 0.25],
  ['boss_speed_mult', 'float', 0.6],
  ['boss_damage', 'float', 3],
  ['boss_atk_rate', 'float', 1.5],
  ['boss_radius', 'float', 0.55],
  ['boss_value_mult', 'float', 10],
  ['enemy_atk_rate', 'float', 2.0],
  ['hp_base', 'float', 3],
  ['pi_exponent', 'float', 0.7],

  ['loot_hp_base', 'float', 3],
  ['loot_growth', 'float', 1.15],
  ['loot_flat_growth', 'float', 1.12],
  ['loot_flat_after', 'int', 25],
  ['loot_exponent', 'float', 0.8],
  ['min_value', 'int', 2],

  ['tower_castle_margin', 'float', TOWER_CASTLE_MARGIN],
  ['tower_upgrade_max_level', 'int', TOWER_UPGRADE.maxLevel],
  ['tower_start_level_mid_cost', 'float', 120],
  ['tower_start_level_high_cost', 'float', 850],
  ['tower_upgrade_cost_base', 'float', 0.6],
  ['tower_upgrade_cost_min', 'float', 15],
  ['tower_upgrade_cost_growth', 'float', 1.6],
  ['tower_dmg_mult', 'float', TOWER_UPGRADE.dmgMult],
  ['tower_range_add', 'float', TOWER_UPGRADE.rangeAdd],
  ['tower_cd_mult', 'float', TOWER_UPGRADE.cdMult],
  ['tower_initial_cd', 'float', 0.8],
  ['tower_table_offset_x', 'float', 0.05],
  ['tower_table_offset_y', 'float', 1.05],
  ['tower_table_pickup_radius', 'float', 0.9],
  ['tower_upgrade_pad_radius_min', 'float', 1.15],
  ['tower_upgrade_pad_radius_mid', 'float', 1.4],
  ['tower_upgrade_pad_radius_max', 'float', 1.7],
  ['tower_upgrade_pad_angles', 'int', 16],
  ['tower_upgrade_pad_angle_offset', 'float', Math.PI * 0.75],
  ['tower_upgrade_fallback_x', 'float', -1.15],
  ['tower_upgrade_fallback_y', 'float', 0.6],
  ['pad_radius', 'float', 1.25],
  ['pad_table_radius', 'float', 0.95],
  ['pad_kennel_radius', 'float', 1.1],
  ['pad_peon_radius', 'float', 1.2],
  ['pad_upgrade_radius', 'float', 1.05],
  ['pad_small_stand_radius', 'float', 0.6],
  ['pad_stand_radius', 'float', 0.85],
  ['pad_cool_upgrade', 'float', 1.0],
  ['pad_cool_repeat', 'float', 1.2],
  ['pad_cool_upgrade_pad', 'float', 1.5],
  ['repair_hp_add', 'float', 5],
  ['castle_level_max', 'int', 5],

  ['forge_mult', 'float', FORGE_MULT],
  ['repeat_cost_mult', 'float', REPEAT_COST_MULT],
  ['repeat_cost_mult_forge', 'float', REPEAT_COST_MULT_BY.forge ?? REPEAT_COST_MULT],

  ['prop_tries', 'int', 20],
  ['prop_keep_player', 'float', 1.2],
  ['prop_keep_pad_tower', 'float', 3.1],
  ['prop_keep_pad_other', 'float', 1.5],
  ['prop_keep_dog', 'float', 1.4],
  ['prop_keep_peon', 'float', 1.5],
  ['prop_min_gap', 'float', 0.75],
  ['prop_min_reach', 'float', 0.3],

  ['drop_scatter_max', 'int', 6],
  ['drop_scatter_speed_min', 'float', 0.8],
  ['drop_scatter_speed_max', 'float', 2.0],
  ['drop_lift_min', 'float', 3],
  ['drop_lift_max', 'float', 5],
  ['drop_gravity', 'float', 18],
  ['drop_spawn_z', 'float', 0.4],
  ['drop_rest_z', 'float', 0.05],
  ['drop_rest_age', 'float', 0.25],
  ['drop_roll_out_radius', 'float', 0.15],

  ['enemy_atk_initial', 'float', 0.5],
  ['enemy_avoid_scale', 'float', 0.8],
  ['enemy_castle_pad', 'float', 0.05],
  ['enemy_moat_radius_add', 'float', 1.8],

  ['dog_count_max', 'int', 6],
  ['dog_speed_base', 'float', 4.8],
  ['dog_speed_step', 'float', 0.3],
  ['dog_capacity_base', 'float', 6],
  ['dog_capacity_step', 'float', 3],
  ['dog_dmg_base', 'float', 1.5],
  ['dog_dmg_step', 'float', 1.4],
  ['dog_atk_cd', 'float', HELPERS.dog.atkCd],
  ['dog_aggro_range', 'float', HELPERS.dog.aggroRange],
  ['dog_hunt_range', 'float', HELPERS.dog.huntRange],
  ['dog_home_offset_x', 'float', HELPERS.dog.homeOffset.x],
  ['peon_count_max', 'int', 8],
  ['peon_speed_base', 'float', 4.4],
  ['peon_speed_step', 'float', 0.3],
  ['peon_capacity_level', 'float', 15],
  ['peon_capacity_quad', 'float', 0.15],
  ['peon_table_rate_base', 'float', 25],
  ['peon_table_rate_step', 'float', 10],
  ['peon_home_offset_x', 'float', HELPERS.peon.homeOffset.x],
  ['helper_radius_dog', 'float', HELPERS.radius.dog],
  ['helper_radius_peon', 'float', HELPERS.radius.peon],
  ['helper_pickup_range', 'float', HELPERS.pickupRange],
  ['helper_table_range', 'float', HELPERS.tableRange],
  ['helper_deliver_range', 'float', HELPERS.deliverRange],
  ['helper_follow_dist', 'float', HELPERS.followDist],
  ['helper_player_radius', 'float', 0.28],
  ['building_radius', 'float', 0.5],
  ['kennel_home_radius', 'float', 0.4],
  ['hut_home_radius', 'float', 0.55],

  // from the prototype's sim.ts: reach, timing and rate constants the systems read
  ['enemy_hit_flash', 'float', 0.12],
  ['enemy_heal_flash', 'float', 0.45],
  ['enemy_lunge_cast', 'float', 0.6],
  ['enemy_lunge_attack', 'float', 0.25],
  ['wolf_wave_step', 'float', 0.03],
  ['whirlwind_reach_pad', 'float', 0.3],
  ['player_body_radius', 'float', 0.3],
  ['player_sword_anim', 'float', 0.18],
  ['player_bow_anim', 'float', 0.3],
  ['player_shot_z', 'float', 0.75],
  ['player_shot_arc', 'float', 0.4],
  ['shot_target_z', 'float', 0.4],
  ['magnet_pull_rate', 'float', 10],
  ['magnet_min_dist', 'float', 0.2],
  ['transfer_table_base', 'float', 20],
  ['transfer_table_mult', 'float', 2.5],
  ['transfer_pad_base', 'float', 15],
  ['transfer_pad_mult', 'float', 1.6],
  ['pierce_radius', 'float', 1.4],
  ['arrow_rain_every', 'int', 4],
  ['drop_castle_pad', 'float', 0.2],
  ['coin_claim_age', 'float', 0.4],
  ['dog_per_enemy', 'int', 2],
  ['dog_reach_pad', 'float', 0.35],
  ['dog_attack_anim', 'float', 0.2],
  ['dog_follow_offset', 'float', 2.5],
  ['dog_follow_spread', 'float', 0.55],
  ['dog_follow_radius', 'float', 1.1],
  ['dog_follow_slot_step', 'float', 0.15],
  ['peon_score_dist', 'float', 0.5],
  ['peon_idle_offset', 'float', 2.5],
  ['peon_idle_spread', 'float', 0.35],
  ['peon_idle_y', 'float', 0.8],
  ['peon_idle_y_step', 'float', 0.3],
  ['peon_spot_spread', 'float', 0.3],
  ['peon_spot_y', 'float', 0.45],
  ['helper_goal_pad', 'float', 0.25],
  ['helper_body_pad', 'float', 0.2],
  ['helper_spawn_offset_x', 'float', 0.4],
  ['helper_spawn_offset_y', 'float', 0.7],
  ['helper_deliver_flies', 'int', 10],
  ['tower_upgrade_pad_play_margin', 'float', 1.0],
  ['tower_upgrade_pad_base_margin', 'float', 0.75],

  ['hand_size', 'int', 3],
  ['reroll_base', 'int', 5],
  ['reroll_mult', 'float', 1.5],
];

const enemyKinds = Object.entries(ENEMY_KINDS).map(([kind, d]) => ({
  kind, hp: d.hp, speed: d.speed, value: d.value, r: d.r, dmg: d.dmg,
  from_wave: d.from, share: d.share, grow: d.grow, share_max: d.max, fly: d.fly,
  // the mage heals its neighbours: a behaviour field, not a branch on the kind id
  casts_heal: kind === 'shaman',
  roll_rank: ({ shaman: 1, bat: 2, runner: 3 } as Record<string, number>)[kind] ?? 0,
}));

const difficulties = Object.entries(DIFFICULTY).map(([name, d]) => ({
  name, grow: d.grow, mid: d.mid, late: d.late, count: d.count, loot: d.loot, clear_heal: d.clearHeal,
}));

const towerStats = Object.entries(TOWER_STATS).map(([type, s]) => ({
  type, range: s.range, cd: s.cd, dmg: s.dmg, speed: s.speed, splash: s.splash, muzzle: s.muzzle,
  // the fields the systems read instead of branching on a tower id
  arc: type === 'cannon' ? 1.6 : 0.4,
  sfx: type === 'cannon' ? 'cannon' : 'arrow',
  hits_flyers: type !== 'cannon',
  rate_mod: type === 'archer' ? 'archer_rate' : '',
  splash_mod: type === 'cannon' ? 'cannon_splash' : '',
  damage_mod: type === 'archer' ? 'archer_dmg' : '',
  boss_mod: type === 'cannon' ? 'cannon_boss' : '',
  arrow_rain: type === 'archer',
}));

const pads = PAD_DEFS.map((d, i) => {
  const isBuild = d.type === 'archer' || d.type === 'cannon';
  const kind = isBuild ? 'build' : d.type;
  return {
    index: i, kind, x: d.x, y: d.y, cost: d.cost, unlock: d.unlock, repeat: !!d.repeat,
    tower_type: isBuild ? d.type : '',
    helper_kind: d.type === 'kennel' ? 'dog' : d.type === 'peon' ? 'peon' : '',
    repeat_cost_mult: REPEAT_COST_MULT_BY[d.type as keyof typeof REPEAT_COST_MULT_BY] ?? REPEAT_COST_MULT,
  };
});

const propKinds = PROP_KINDS.map(k => ({
  models: k.models, count: k.count, r0: k.r0, r1: k.r1, s0: k.s0, s1: k.s1,
}));

const propSolids = Object.entries(PROP_SOLID).map(([model, parts]) => ({
  model, parts: parts.map(p => ({ r: p.r, half: p.half ?? 0 })),
}));

const TABLES: [string, any][] = [
  ['enemy_kinds', enemyKinds],
  ['difficulties', difficulties],
  ['tower_stats', towerStats],
  ['pads', pads],
  ['prop_kinds', propKinds],
  ['prop_solids', propSolids],
];

const num = (v: number) => {
  if (!Number.isFinite(v)) throw new Error(`bad number ${v}`);
  return Number.isInteger(v) ? String(v) : String(v);
};
const gdStr = (s: string) => JSON.stringify(s);
const gdVariant = (v: any): string => {
  if (typeof v === 'number') return num(v);
  if (typeof v === 'boolean') return v ? 'true' : 'false';
  if (typeof v === 'string') return gdStr(v);
  if (Array.isArray(v)) return '[' + v.map(gdVariant).join(', ') + ']';
  if (v && typeof v === 'object') {
    return '{' + Object.entries(v).map(([k, x]) => `${gdStr(k)}: ${gdVariant(x)}`).join(', ') + '}';
  }
  throw new Error(`cannot emit ${v}`);
};

// ---------- the class ----------
const header = `class_name Balance
extends Resource
## The balance and content numbers of one run, as data (agents.md section 1).
##
## Generated from the prototype's config.ts by tools/reference/gen_balance.ts so no value in
## data/balance.tres is retyped by hand; edit the generator or the .tres, never a copy here.
## E2 carries the prototype's tables (pads, enemy kinds, towers, props, helpers) in this one
## file; T3.1 moves each into its own Def class and T4.1 moves the pad ring into data/pads/.

`;
let cls = header;
for (const [name, type, value] of S) {
  cls += `@export var ${name}: ${type === 'Array' ? 'Array' : type} = ${gdVariant(value)}\n`;
}
cls += '\n';
for (const [name, value] of TABLES) {
  cls += `## Table: ${value.length} entries.\n@export var ${name}: Array = []\n`;
}

// ---------- the resource ----------
let tres = `[gd_resource type="Resource" script_class="Balance" load_steps=2 format=3]

[ext_resource type="Script" path="res://sim/data/defs/balance.gd" id="1"]

[resource]
script = ExtResource("1")
`;
for (const [name, , value] of S) tres += `${name} = ${gdVariant(value)}\n`;
for (const [name, value] of TABLES) tres += `${name} = ${gdVariant(value)}\n`;

fs.writeFileSync(process.argv[2], cls);
fs.writeFileSync(process.argv[3], tres);
console.log(`balance.gd: ${cls.split('\n').length} lines, balance.tres: ${tres.split('\n').length} lines`);
