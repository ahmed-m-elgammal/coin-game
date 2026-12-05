// Reference recorder: runs the prototype's own simulation under a seeded PRNG and
// writes the fixtures the Godot port is checked against.
//
// Only change to the copied prototype source: five private helpers in game/sim.ts are
// exported (visibility only, no behaviour change) so their outputs can be recorded.
import * as fs from 'fs';
import { autopilotDir } from './proto-src/game/cheats';
import {
  createGame, step,
  crossesCastle, waypoint, avoidSolids, solidGap, solidCore,
} from './proto-src/game/sim';
import type { GameState, Solid, Vec } from './proto-src/game/types';

let drawCount = 0;
let rngState = 0;

function mulberry32(a: number) {
  let s = a | 0;
  rngState = s >>> 0;
  return function () {
    drawCount++;
    s = (s + 0x6D2B79F5) | 0;
    rngState = s >>> 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const round6 = (v: number) => Math.round(v * 1e6) / 1e6;

function seededGame(seed: number): GameState {
  (Math as any).random = mulberry32(seed);
  return createGame('normal');
}

// The prototype's own dev autopilot, played to the death on fixed seeds. Cards are off:
// the E2 port has no cards yet (E8), so the medians are only comparable without them.
const AUTO_SEEDS = [2026, 777, 1234, 424242, 99, 31415];
const AUTO_DIFFS = ['normal', 'hard', 'nightmare'];

function median(xs: number[]): number {
  const s = [...xs].sort((a, b) => a - b);
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : Math.round((s[m - 1] + s[m]) / 2);
}

function dumpAuto(runs: number) {
  const out: Record<string, unknown> = { cards_on: false, runs_per_difficulty: runs, seeds: AUTO_SEEDS.slice(0, runs), difficulties: {} };
  for (const diff of AUTO_DIFFS) {
    const waves: number[] = [];
    const ticks: number[] = [];
    for (let i = 0; i < runs; i++) {
      (Math as any).random = mulberry32(AUTO_SEEDS[i % AUTO_SEEDS.length]);
      const G = createGame(diff as any);
      G.cardsOn = false;
      G.dev.autoplay = true;
      let n = 0;
      while (!G.over && n < 200000) {
        G.events.length = 0;
        step(G, 1 / 60, autopilotDir(G));
        n++;
      }
      waves.push(G.wave);
      ticks.push(n);
    }
    (out.difficulties as any)[diff] = { waves, median: median(waves), ticks };
  }
  return out;
}

const scenario = process.argv[2];
const outPath = process.argv[3];

function dumpProps() {
  const seed = 1234;
  const G = seededGame(seed);
  const props = G.props.map(p => ({ model: p.model, x: round6(p.x), y: round6(p.y), rot: round6(p.rot), scale: round6(p.scale) }));
  const solids = G.solids.map(s => ({ x: round6(s.x), y: round6(s.y), r: round6(s.r), hx: round6(s.hx ?? 0), hy: round6(s.hy ?? 0) }));
  const pads = G.pads.map(p => ({ id: p.id, type: p.type, x: round6(p.x), y: round6(p.y), cost: p.cost, unlock: p.unlock, repeat: !!p.repeat, active: p.active }));
  return { seed, props, solids, pads, base_hp: G.base.hp, player: { x: G.player.x, y: G.player.y } };
}

function dumpCollision() {
  const seed = 1234;
  const G = seededGame(seed);
  const solids = G.solids;

  // crosses_castle: a fixed spread of segments around the castle
  const crosses: any[] = [];
  for (let i = 0; i < 240; i++) {
    const ax = 60 + (((i * 37) % 121) - 60) / 6;
    const ay = 60 + (((i * 53) % 113) - 56) / 6;
    const bx = 60 + (((i * 71) % 97) - 48) / 5;
    const by = 60 + (((i * 29) % 103) - 51) / 5;
    crosses.push({ a: [round6(ax), round6(ay)], b: [round6(bx), round6(by)], hit: crossesCastle(ax, ay, bx, by) });
  }

  // waypoint: same segments, plus the corner chosen when the castle is in the way
  const wps: any[] = [];
  for (let i = 0; i < 240; i++) {
    const from: Vec = { x: 60 + (((i * 41) % 131) - 65) / 7, y: 60 + (((i * 59) % 127) - 63) / 7 };
    const goal: Vec = { x: 60 + (((i * 23) % 139) - 69) / 4, y: 60 + (((i * 17) % 149) - 74) / 4 };
    const w = waypoint(from, goal);
    wps.push({ from: [round6(from.x), round6(from.y)], goal: [round6(goal.x), round6(goal.y)], out: [round6(w.x), round6(w.y)] });
  }

  // solid_core / solid_gap over the real solid list
  const gaps: any[] = [];
  for (let i = 0; i < 120; i++) {
    const a = solids[(i * 7) % solids.length];
    const b = solids[(i * 13 + 3) % solids.length];
    const p: Vec = { x: a.x + ((i % 9) - 4) / 3, y: a.y + ((i % 7) - 3) / 3 };
    const core = solidCore(a, p);
    gaps.push({
      a: [round6(a.x), round6(a.y), round6(a.r), round6(a.hx ?? 0), round6(a.hy ?? 0)],
      b: [round6(b.x), round6(b.y), round6(b.r), round6(b.hx ?? 0), round6(b.hy ?? 0)],
      p: [round6(p.x), round6(p.y)],
      core: [round6(core.x), round6(core.y)],
      gap: round6(solidGap(a, b)),
    });
  }

  // avoid_solids: push a body out of the real solid list, with and without a heading
  const avoid: any[] = [];
  for (let i = 0; i < 240; i++) {
    const s = solids[(i * 11) % solids.length];
    const e: Vec = { x: s.x + ((i % 13) - 6) / 20, y: s.y + ((i % 17) - 8) / 20 };
    const ang = (i / 240) * Math.PI * 2;
    const dirX = Math.cos(ang), dirY = Math.sin(ang);
    const withDir = i % 2 === 0;
    const side = i % 4 < 2 ? 1 : -1;
    const before = [round6(e.x), round6(e.y)];
    if (withDir) avoidSolids(G, e, 0.25, dirX, dirY, 0.073, side);
    else avoidSolids(G, e, 0.25);
    avoid.push({ before, with_dir: withDir, dir: [round6(dirX), round6(dirY)], step: 0.073, side, after: [round6(e.x), round6(e.y)] });
  }

  return { seed, solids_count: solids.length, crosses, waypoints: wps, gaps, avoid };
}

// 20 input segments of 3 s each = 60 s of play, sampled every 6th frame (10 Hz).
const DIRS: number[][] = [
  [0, 0], [1, 0], [0.6, 0.8], [0, 1], [-0.8, 0.6], [0, 0], [-1, 0], [-0.5, -0.87],
  [0, -1], [0.87, -0.5], [0, 0], [1, 0], [0, -1], [-1, 0], [0, 1], [0.7, 0.7],
  [-0.7, 0.7], [0, 0], [0.3, -0.95], [0, 0],
];

function dumpTimeline(seed: number) {
  const G = seededGame(seed);
  const dt = 1 / 60;
  const framesPerSegment = 180;
  const total = DIRS.length * framesPerSegment;
  const samples: any[] = [];
  for (let f = 0; f < total; f++) {
    const dir = DIRS[Math.floor(f / framesPerSegment)];
    step(G, dt, { x: dir[0], y: dir[1] });
    if (f % 6 === 0) {
      samples.push({
        f,
        t: round6(G.t),
        wave: G.wave,
        spawn_left: G.spawnLeft,
        base_hp: round6(G.base.hp),
        coins: round6(G.player.coins),
        px: round6(G.player.x),
        py: round6(G.player.y),
        enemies: G.enemies.map(e => [e.id, e.kind, round6(e.x), round6(e.y), round6(e.hp)]),
        shots: G.shots.length,
        drops: G.drops.length,
        buildings: G.buildings.length,
        helpers: G.helpers.length,
        pads_done: G.pads.filter(p => p.done).length,
        rng_draws: drawCount,
        rng_state: rngState,
      });
    }
  }
  return {
    seed, dt, frames_per_segment: framesPerSegment, segments: DIRS, total_frames: total, sample_every: 6,
    samples,
    end: {
      rng_draws: drawCount, rng_state: rngState,
      t: round6(G.t), wave: G.wave, base_hp: round6(G.base.hp), base_max: G.base.max,
      coins: G.player.coins, over: G.over,
      enemies: G.enemies.length, drops: G.drops.length, shots: G.shots.length,
      buildings: G.buildings.length, pads_done: G.pads.filter(p => p.done).length,
      stats: {
        earned: G.stats.earned, spent: G.stats.spent, kills: G.stats.kills,
        base_damage: G.stats.baseDamage, spawned: G.stats.spawned, spawned_kind: G.stats.spawnedKind,
      },
    },
  };
}

function dumpRng() {
  const out: any = {};
  for (const s of [1, 777, 1234, 2026]) {
    const f = mulberry32(s);
    const draws: number[] = [];
    for (let i = 0; i < 8; i++) draws.push(f());
    out[String(s)] = draws;
  }
  return { draws_per_seed: 8, seeds: out };
}

let data: any;
if (scenario === 'rng') data = dumpRng();
else if (scenario === 'props') data = dumpProps();
else if (scenario === 'collision') data = dumpCollision();
else if (scenario === 'timeline') data = dumpTimeline(Number(process.argv[4] ?? 2026));
else if (scenario === 'auto') data = dumpAuto(Number(process.argv[4] ?? 6));
else { console.error('unknown scenario'); process.exit(2); }
fs.writeFileSync(outPath, JSON.stringify(data));
console.log(`${scenario}: wrote ${outPath} (${(fs.statSync(outPath).size / 1024).toFixed(1)} KB)`);
