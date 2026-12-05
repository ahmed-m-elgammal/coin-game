# Coinkeep: analysis, Godot 4.7.2 port plan, content brainstorm

Analysis of [pablitofernandez/coinkeep](https://github.com/pablitofernandez/coinkeep) at v0.6.0 (the version in `package.json`, last `CHANGELOG.md` entry 0.6.0, 2026-11-11), plus a plan to rebuild it in Godot 4.7.2 and a design pass for mobile and more content.

Written 2026-12-05. Planning only: no code, no branch, nothing deployed. Suggested location in the repo: `docs/plans/2026-12-05-coinkeep-godot-port-plan.md`.

Everything in Part 1 and Part 2 comes from reading the source, not from the README. Where I quote a number from `CLAUDE.md` (the author's own notes to his AI assistant) I say so, because those numbers are playtest measurements, not code.

## 0. What was read, and what was checked outside the repo

Source inventory:

- 23 TypeScript files, 6,244 lines under `src/`.
- `index.html` (72 lines), `src/style.css` (292), `vite.config.ts` (57), `supabase/schema.sql` (134), `scripts/pull-logs.mjs`, `scripts/clean-log.mjs`, `tools/fbx2glb.mjs`.
- `poc/index.html`, a 678 line single file prototype that predates the module split.
- `CLAUDE.md` (301 lines), `CHANGELOG.md`, `CHANGELOG.es.md`, `README.md`, `ASSET_MANIFEST.txt`.
- Assets counted from the manifest: 155 files under `public/models/`, 8.12 MB total, of which 139 are `.glb` or `.gltf` and the rest are shared textures, credits and licences; 55 MP3 files in `public/sounds/`, 0.24 MB, in 11 groups of five variants. Biggest single file is `public/models/animals/wolf.glb` at 1.92 MB; the two KayKit animation libraries `Rig_Medium_General.glb` and `Rig_Medium_MovementBasic.glb` are 809 KB and 673 KB.

Engine facts were checked against the live Godot sources on 2026-12-05, because the plan depends on 4.7 specifics:

- Godot 4.7 release page, https://godotengine.org/releases/4.7/
- Godot 4.7.2 maintenance release, 18 August 2026, https://godotengine.org/article/maintenance-release-godot-4-7-2/
- Exporting for the Web (4.7 docs), https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html
- Exporting for Android (4.7 docs), https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html
- Overview of renderers, https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html
- `Camera3D` class reference (4.7), https://docs.godotengine.org/en/stable/classes/class_camera3d.html
- `DisplayServer` class reference, `get_display_safe_area()`, https://docs.godotengine.org/en/stable/classes/class_displayserver.html

Three of those facts decide parts of the plan, so they are stated up front rather than buried:

1. Godot 4 projects written in C# cannot be exported to the web. The 4.7 web export page says so in as many words, and C# on Android/iOS is still flagged experimental. A port that has to ship both Android and web is a GDScript port.
2. The Compatibility renderer is the only renderer available on the web, because it is the only one that runs on WebGL 2. Android defaults to the Mobile renderer. Any effect or shader work has to exist in the Compatibility feature set if the web build matters.
3. Web export defaults to single threaded since 4.3 and needs no COOP/COEP headers that way. Threaded exports need cross origin isolation, which blocks third party fetches such as a Supabase call. That is a direct constraint on the leaderboard and telemetry design.

---

# Part 1: the analysis

## 1.1 What the game actually is

A single player isometric tower defense that runs in a browser tab. You control one rogue (`makeKnight()` in `src/render/kit.ts`) around a castle in a forest clearing. The rogue attacks on its own: dagger when an enemy is inside `PLAYER.sword.range` (1.5 tiles), crossbow out to `PLAYER.bow.range` (5.0). Kills drop coins. Coins land on the ground and stick to a stack on the rogue's back. You spend them by standing on a glowing pad until the pad is paid off, which raises a tower, upgrades one, buffs the hero, repairs and enlarges the castle, or hires wolves and peasants. Waves of skeletons walk in from the treeline; every fifth wave is a boss. Killing a boss earns a hand of three cards, you keep one, and the game is paused until you pick. Three difficulties, a global leaderboard on Supabase, anonymous per-wave telemetry, Spanish and English UI.

Two structural decisions explain most of the codebase:

- **The simulation is pure.** `src/game/sim.ts` imports `src/i18n.ts` and `src/config.ts` and nothing else. No Three.js, no DOM. `step(G, dt, dir)` mutates a plain `GameState` object and pushes `GameEvent` records into `G.events`.
- **Everything tunable lives in one file.** `src/config.ts` holds world size, player stats, wave curves, enemy kinds, all 26 pad definitions, helper formulas, forge multiplier and tower stats. `sim.ts` holds the mechanics that use them.

That split is why a port is realistic at all: roughly 1,400 lines of pure game logic can be translated almost line by line, and the rest is presentation that gets replaced.

## 1.2 The loop, frame by frame

`src/main.ts`, function `frame(now)`:

1. `requestAnimationFrame` re-arms itself.
2. Frame limiter: if less than `MIN_FRAME_MS` (10 ms) has passed, the frame is dropped. This caps at roughly 60 fps on 120 Hz screens. The comment explains why the threshold is loose: at 16.7 ms a frame arriving a hair early was skipped and then two steps ran, which stuttered on iPhone.
3. `dt = min(0.1, (now - last) / 1000)`, then snapped to `FIXED = 1/60` when within 2 ms, so a 60 Hz display runs exactly one step per frame.
4. In title mode it advances the showcase scene and returns. Otherwise it reads `input.screenDir()`, converts with `screenToWorld()`, and accumulates into `acc`; `while (acc >= FIXED) { step(G, FIXED, dir); acc -= FIXED; }`.
5. `sound.handle(G, G.events)`, then `view.render(G, simDt)` (which consumes and clears `G.events`), then `updateHud()`, `devlog.update(G)`, `telemetry.update(G)`.

`src/game/sim.ts`, function `step(G, dt, dir)`, in order:

1. If `G.over`, return.
2. If a card offer is open, return. The whole game stops, including `G.t`, until `pickCard` is called. The autopilot picks at random instead.
3. If `G.cardsPending > 0` (a boss died), draw a hand, set `G.offer`, return. So a boss death costs a frame of simulation and then a full pause.
4. `G.t += dt`, then `updateWaves`, `updatePlayer`, `updateEnemies`, `updateBuildings`, `updateShots`, `updateDrops`, `updateHelpers`, and optionally `autoplay`.

Every stage reads and writes the same flat `GameState`. There is no entity component system, no spatial index, and no fixed update order subtleties beyond the sequence above.

## 1.3 Systems

### Simulation and time

- Fixed step of 1/60 s, accumulator in `main.ts`, no catch-up cap beyond the 0.1 s `dt` clamp.
- `G.t` is game time and only advances inside `step`, so a paused card screen freezes it. Wave duration in logs is `G.t - s.lastT`.
- Speed control for the developer menu lives in `main.ts` as `time: TimeControl` with `scale`, `paused`, `stepOnce`, `turboTo`. `turbo()` runs 60 steps per 25 ms slice with autopilot on and marks `G.cheated = true`.
- No determinism. `Math.random()` is called in `placeProps`, `pickEnemyKind`, `enemyStats` (speed jitter), `spawnEnemy` (spawn angle), `killEnemy` (coin scatter velocity), `drawHand`, and in the view for particles. There is no seed and no replay. Two identical runs are impossible, which is why balance work leans on medians of six to eight autopilot runs rather than on exact comparisons.

### Waves

`updateWaves(G, dt)` in `sim.ts` plus `WAVES` and `DIFFICULTY` in `config.ts`:

- First wave after 5 s (`WAVES.firstDelay`). Maximum 40 s between waves (`interval`). After a full clear the timer is clamped down to `breakTime` (8 s) and the castle heals `DIFFICULTY[diff].clearHeal` plus `G.mods.clearHeal` of its maximum.
- `waveCount(wave, diff) = round((4 + wave * 2) * DIFFICULTY[diff].count * G.mods.enemyCount)`.
- Enemies are spread over `spawnWindow` 13 s: `spawnTimer = max(0.25, 13 / count)`.
- Every `WAVES.bossEvery` (5) waves, one boss spawns immediately at wave start, at `WAVES.bossHp` (6) times the warrior's health.
- Wave end: `waveEndBonuses` pays the interest and cart cards, then `logWave` writes a `WaveLog` snapshot into `G.stats.waves`.

### Enemies

`ENEMY_KINDS` in `config.ts`, `pickEnemyKind`, `spawnEnemy`, `enemyStats`, `updateEnemies`, `shamanCast`.

| Kind | In code | From wave | HP × | Speed × | Value × | Radius | Flight |
|---|---|---|---|---|---|---|---|
| Warrior | `zombie` | 1 | 1 | 1 | 1 | 0.30 | 0 |
| Minion | `runner` | 3 | 0.5 | 1.75 | 0.8 | 0.27 | 0 |
| Bat | `bat` | 6 | 0.55 | 1.3 | 1 | 0.28 | 0.95 |
| Mage | `shaman` | 8 | 2.2 | 0.8 | 3 | 0.30 | 0 |

The names are still the old ones: the model is a skeleton but the code says `zombie`, the runner is `runner`, and the wolf is still `dog` and its building still `kennel`. Any port has to carry that naming or rename carefully across `types.ts`, `config.ts`, `stats.ts`, `audio.ts` and `view.ts`.

Behaviour:

- Movement is straight line to `BASE`. There is no pathfinding. Obstacles are handled by `avoidSolids(G, e, r, dirX, dirY, step, side)`, which pushes the enemy out of a circle or capsule and, when it was heading straight in, slides it sideways. Each enemy picks a preferred side from `e.id % 2`, which stops a crowd piling on one edge.
- Attack when the Chebyshev distance to the base centre is under `CASTLE_HALF + e.r + 0.05`. The castle is a square for collision, deliberately, because the corner turrets stick out and a circle let the player clip into them.
- Separation is a full O(n²) double loop over `G.enemies`, with flyers ignoring ground enemies. At wave 40 that is hundreds of pairs per tick.
- Mage: `shamanCast` heals `SHAMAN.pct` (18%) of max health to everything within `SHAMAN.range` (2.8) every 3.2 s, first cast at 1.5 s. Cards can cut it to `0.4^n` via `mods.mageHeal`.
- Card interactions are applied in `cardDamage(G, e, dmg, source)`, which multiplies by `allDmg`, then per source (`archerDmg`, `swordDmg`, `wolfDmg` with a wave scaling when Pack is held), then per target (`flyDmg`, `bossDmg`, `cannonBoss`, `wolfBoss`).

### Player

`updatePlayer(G, dt, dir)`, `PLAYER` in `config.ts`.

- Speed 4.4 tiles/s, times `mods.moveSpeed` and `G.dev.playerSpeed`.
- Automatic weapon choice: nearest enemy measured to the edge of its body. Inside 1.5 tiles it slashes (2 damage, 0.35 s cooldown, instant hit). Inside 5.0 it fires an arrow (1 damage, 0.55 s cooldown, 13 tiles/s projectile with a small arc). Anything beyond 5.0 is ignored.
- Damage scales with `G.towerMult` (the forge), `PLAYER.powerMult` (1.4 per Power pad level, multiplied into `swordDmg` and `bowDmg` in `completePad`) and the card multipliers.
- Coin magnet: `PLAYER.magnetRange` 1.8 tiles times `mods.magnet`, pickup at 0.35 tiles.
- Pad interaction: `PLAYER.padDelay` 0.4 s of standing before payment starts, so walking across a pad does not spend money. Then `G.transferAcc += dt * max(15, remaining * 1.6)` coins per second, capped by coins held. Standing on a tower's loot table transfers at `max(20, table * 2.5)` per second.
- Collision: castle as a square of half side `CASTLE_HALF + PLAYER_RADIUS` (1.71), buildings and helper homes as circles, scenery through `avoidSolids`, and a hard clamp to `WORLD.playRadius` (17).

### Towers, projectiles

`TOWER_STATS`, `TOWER_UPGRADE`, `towerStats(G, b)`, `updateBuildings`, `updateShots`.

| | Range | Cooldown | Damage | Projectile speed | Splash | Muzzle height |
|---|---|---|---|---|---|---|
| Archer | 4.6 | 0.70 | 1.6 | 12 | 0 | 2.0 |
| Cannon | 3.8 | 2.00 | 6 | 7 | 1.3 | 1.0 |

- Level scaling: `dmg * 1.35^(level-1)`, `range + 0.3` per level, `cd * 0.92^(level-1)`. Max level 7. Expensive pads start upgraded: `startLevel = 3` at cost 850 and above, `2` at 120 and above, else 1.
- Upgrade price for the next level: `ceil(max(15, baseCost * 0.6) * 1.6^step)`.
- Targeting: closest to the base among enemies inside range, else any enemy that is attacking the castle within `distance to base + BASE_HALF + TOWER_CASTLE_MARGIN`, so every tower can always reach the wall. Cannons skip flyers entirely, and their splash skips flyers too.
- Projectiles home on the target and draw a parabola (`arc` 0.4 for arrows, 1.6 for cannonballs). Splash hits every grounded enemy within radius.
- Arrow rain card: every 4th archer shot fires two extra arrows at the nearest other enemies.

### Pads, economy, helpers

`PAD_DEFS` (26 entries), `completePad`, `addUpgradePad`, `HELPERS`, `updateDog`, `updatePeon`.

The pad list is a hand written layout. `at(dx, dy)` multiplies the offset by `SPREAD = 1.4` tiles, so the first ten pads sit between 3.6 and 7.3 tiles from the base centre, the next eight between 7.7 and 8.4, and the outer eight at about 12 tiles (offset 8, 3.3). Each pad has `cost` and `unlock`, where `unlock` is the number of completed builds needed for the pad to appear (`updateUnlocks`). Costs run 10, 15, 25, 30, 40, 50, 80, 90, 120, 150, 220, 280, 380, 450, 600, 700, then the outer ring from 850 to 2,600.

Repeatable pads get dearer by `REPEAT_COST_MULT` 1.7, except the forge at 1.5. The forge multiplies `G.towerMult` by `FORGE_MULT` 1.25 per level, and `towerMult` multiplies player damage, tower damage and wolf damage. Power multiplies `swordDmg` and `bowDmg` by 1.4. Repair adds 5 to `base.max`, heals to full, and raises `castleLevel` up to 5, which changes the castle model.

Each tower gets its own small upgrade pad, placed by `addUpgradePad`, which scans three radii and 16 angles for a free spot against a list of occupied circles and falls back to a fixed offset.

Money has five sources in `stats.earned`: `ground` (drops the player picked up), `table` (loot tables next to towers), `dog`, `peon`, `bonus` (interest card). A tower kill sends the value to `byTower.table`; every other kill splits the value into at most 6 physical `Drop` coins with gravity and horizontal velocity, so the player has to collect them.

Helpers:

- Wolf (`dog`): `count = min(level, 6)`, speed `4.8 + 0.3` per level, capacity `6 + 3` per level, bite `1.5 * 1.4^(level-1)` every 0.6 s, aggro at 3.5 tiles, hunts enemies within 9 tiles of the player, at most 2 wolves per enemy.
- Peon: `count = min(level, 8)`, capacity `round(15 * level * (1 + 0.15 * (level-1)))`, drains tables at `25 + 10` per level per second.
- Both use `waypoint()` with a Liang-Barsky segment test against the castle square, so they walk around the castle instead of through it.

### Cards

`src/game/cards.ts`: 28 cards, `CARDS`, `RARITY_WEIGHT` (common 55, rare 35, epic 10), `CARD_RULES` (hand 3, `rerollBase` 5, `rerollMult` 1.5), `computeMods`, `drawHand`, `rerollCost`.

- Offered only when a boss dies (`killEnemy` increments `G.cardsPending`), so roughly one hand per five waves.
- `drawHand` guarantees at least one non-common card by forcing the last pick from the non-common pool when the first two were common. `when` predicates gate cards that need a cannon, wolves, a cannon pad, an archer, an active upgrade pad or `base.max > 40`.
- Continuous effects are aggregated into `G.mods` by `computeMods` and read by `cardDamage`, `towerStats`, `spawnEnemy` (loot and count), `waveEndBonuses`, `shamanCast`, `updateEnemies` (moat and boiling oil), `updateShots` (pierce).
- One off effects are hand written branches in `pickCard`: reinforced walls, blood pact, discount, foundations, apprentice.
- Reroll costs coins in hand: `round((5 + wave) * 1.5^rerolls)`, counted in `stats.spent.reroll`.

### Events, render and audio handoff

`GameEvent` in `types.ts` has nine variants: `sfx`, `text`, `coinFly`, `boom`, `enemyDied`, `built`, `towerUpgraded`, `baseHit`, `padUpgraded`. `sim.ts` pushes them; `Sound.handle` turns them into audio; `View.handle` turns them into effects; `View.render` clears the array after handling. Nothing else in the pipeline is event driven, the renderer polls the state every frame.

### The isometric renderer

`src/render/view.ts`, class `View`, 867 lines.

- `WebGLRenderer` with antialias, `powerPreference: high-performance`, pixel ratio capped at 1.25 on touch devices and 2 elsewhere, `ACESFilmicToneMapping` at exposure 1.05, shadow map `PCFShadowMap` on mobile and `PCFSoftShadowMap` on desktop. No post processing at all, which the author states as a design rule in `CLAUDE.md`.
- Lights: `HemisphereLight('#dff1ff', '#55703a', 1.4)` plus a `DirectionalLight('#fff1d6', 2.6)` with a 1024 (mobile) or 2048 shadow map, orthographic shadow camera of half extent 16, bias -0.0004, normalBias 0.03. The sun follows the player each frame so the shadow map stays tight.
- Camera: `OrthographicCamera` at offset (12, 14, 12) from a target that lerps toward the player at `dt * 6`. That is a 45 degree yaw and about 39.5 degrees of elevation. `resize()` sets `halfH = max(6.5, 5.2 * h / w)` and `halfW = halfH * w / h`, so landscape shows about 13 tiles vertically and portrait guarantees a minimum width instead of cropping the pad ring.
- World: one 120 by 120 ground plane, a forest floor shape with an irregular hole (`blobPts`), two dirt clearing blobs, 900 grass tufts of three instanced blades each, then flowers, mushrooms and bushes scattered with `instanced()`. The dense forest is a jittered 1.2 tile grid split into 12 angular sectors, each with 3 tree species, because an instanced mesh is culled as a whole and one ring sized mesh was never culled. Deep forest trees drop their trunk materials (`skipMaterials`).
- Per entity type there is a `Map` keyed by id (`enemies`, `towers`, `pads`, `shots`, `helpers`, `homes`), and the sync functions create, update and delete entries. Enemies off screen are hidden and not animated (`onScreen`), which matters because most of a big wave is outside the view.
- Dying enemies are kept in a separate `dying` list for 1.2 s, sinking into the ground, capped at 40.
- Coins are one `InstancedMesh` of `MAX_COINS` 4000 with per frame matrix writes: ground coins hovering and spinning, up to 50 coins in the player's back stack with a sway that grows with stack height, coins on wolf backs and in peon baskets, 48 per loot table in four columns, plus parabolic flyers capped at 150.
- Particles exist only as the knight's walking dust (`puffs`), a hard rule from the author's notes.
- `shadowEvery` is 2 on touch devices, with `shadowMap.autoUpdate = false` and `needsUpdate` every second frame, reusing the previous map and its light matrix so static shadows do not shimmer.

### Labels

`src/render/labels.ts`, class `LabelRenderer`, replaces Three.js `CSS2DRenderer`. It walks the scene graph once per frame, projects each `CSS2DObject` with the camera's view projection matrix, hides anything outside the viewport plus a 120 px margin, and only writes `style.transform` when the rounded pixel position changed. `CLAUDE.md` records the measurement: 214 labels cost 0.6 ms per frame versus 2.2 ms for the stock renderer on a PC.

### Model assembly and asset loading

- `src/render/assets.ts`: `FILES` maps seven Kenney, KayKit and Quaternius packs to 155 GLB names. `loadAssets` loads them all with `GLTFLoader`, forces metalness to 0 and roughness to at least 0.75, remaps the Nature Kit's pastel palette through `NATURE_COLORS`, and calls `mergeParts` on skinned models to merge sibling meshes that share material and skeleton. `CLAUDE.md` records the effect: the bat came from FBX in 101 pieces at about 200 draw calls each, now 6 pieces; the frame went from about 1,500 draw calls to 120 to 600.
- `Character` wraps a cloned skinned scene with a mixer, an action map, bone lookup by name, `upperBody(clip, as, bones)` to build a track filtered copy of a clip, and `play` / `once` with crossfades.
- `bake(group, key)` merges every static mesh in a group into one mesh per material, keeps nodes named `flag` or `crystal` separate for animation, and caches by key so 26 identical archer towers share geometry.
- `src/render/kit.ts` assembles the actual characters and buildings: the Rogue at scale 0.46 with a dagger on `handslotr` and a crossbow on `handslotl`, the waist-up slash built from KayKit's `Throw` clip filtered to 13 upper body bones, a procedural `aimCrossbow` that rotates the left arm bones directly because the free KayKit pack has no shooting animation, skeletons at 0.44 (boss 0.8), the wolf at 0.19, towers stacked from Tower Defense Kit pieces where the number of middle sections and the a/b/c variant encode the level, a castle that grows through five levels of keep floors, palisade to stone walls, gate, corner turrets, flags and a crystal, and a peasant hut that gains shutters, a chimney, a banner and a lantern.
- `src/render/models.ts` keeps the few procedural meshes: loot tables, build pads (a merged dashed frame geometry shared by every pad, a fill quad scaled from one edge to show progress), the kennel with five levels, and the coin geometry and material.

### Camera and input

`src/input.ts`, class `Input`. Keyboard arrows and WASD, plus a floating joystick: `pointerdown` anywhere on the body captures the pointer and anchors the joystick, `pointermove` moves the anchor if the finger leaves `JOY_RADIUS` (50 px) so the stick chases the thumb, and `screenDir()` returns a normalized screen vector with a 0.15 dead zone. `preventBrowserZoom()` blocks pinch, double tap zoom and multi finger `touchmove`, because iOS ignores `user-scalable=no`.

`screenToWorld(s)` in `main.ts` converts that screen vector into ground direction: it divides the vertical component by `CAM_ELEVATION_SIN`, rotates by 45 degrees, and renormalizes. That is the whole camera aware input model, and it is worth understanding before porting because Godot can do it in one call.

### Audio and music

- `src/audio.ts`, class `Sound`: a WebAudio graph of compressor, master gain (mute, `sg-muted`) and effects gain. Nine sample groups of five variants each (Kenney impact sounds and footsteps) are fetched and decoded after the first user gesture. The manifest ships 11 groups: `impactMetal_light` and `impactPunch_medium` are not in the `SAMPLES` array, so they are dead weight; the rest is synthesized per `SfxName` in a 20 case switch, with `MIN_GAP` per sound, `MAX_VOICES` 14, `HEAR_RANGE` 14 tiles with a distance volume curve, a rising coin pitch ladder, footsteps every 0.27 s with a different sample on dirt than on grass, and suspension on tab hide.
- `src/music.ts`, class `Music`: a 16 bar D minor piece at 88 bpm scheduled 0.25 s ahead by an 80 ms `setInterval`. Flute melody from data, Karplus-Strong plucked harp precomputed per pitch, detuned saw strings and cello, drums, and a generated 2.4 s convolution reverb at 0.35 wet.

### i18n, news

- `src/i18n.ts`: 128 English keys, typed so a missing Spanish key is a compile error, `t(key, vars)` with `{name}` interpolation, language from `navigator` or `sg-lang`, and `applyStatic()` which fills every `data-i18n`, `data-i18n-html` and `data-i18n-attr` node in `index.html`.
- `src/news.ts` parses the changelog at build time (`?raw` import) with a tiny Markdown subset, extracts `LATEST_VERSION` from the first `## x.y.z` heading, and shows a red dot for returning players who have not seen it (`sg-seen-version`).

### Leaderboard, telemetry, dev logs

- `src/leaderboard.ts`: direct PostgREST calls with `fetch`, 8 s abort, `apikey` header plus `Authorization` only for legacy JWT keys. `cleanName` strips control, zero width and bidi characters and caps at 16. `topScores` orders by `wave.desc,seconds.asc,id.asc`, `rankOf` reads the `content-range` header with `Prefer: count=exact`.
- `supabase/schema.sql`: `scores` with a clean name check, `wave between 1 and 300`, a plausibility check `seconds >= 5 + (wave-1) * 18`, row level security with select and insert for `anon`, column level grants, and a `scores_guard` trigger that refuses inserts past 50 MB. `game_logs` is insert only with a 20 KB payload cap and a `game_logs_guard` trigger allowing 3,000 rows per hour and 300 MB total.
- `src/telemetry.ts`: production only, one row per finished wave plus `over` and `left`, anonymous `session` and `player` UUIDs, version from the build commit (`__APP_VERSION__` in `vite.config.ts`), coarse platform and screen string, `keepalive: true` so a closing tab still sends.
- `src/devlog.ts` plus the `gameLogPlugin` in `vite.config.ts`: development only, `POST /__log` with a same origin and JSON content type check, written to `logs/<session>.json`, with `localStorage` buffering (`sg-pending-logs`) when the server is down.

### Developer tooling

`src/dev/panel.ts` (434 lines, dev build only, loaded by dynamic `import()`), `src/game/cheats.ts` (212 lines of pure functions), `src/render/debugDraw.ts` (one `LineSegments` buffer of 60,000 segments for colliders, ranges and helper paths). The panel covers enemy spawning, wave jumps, castle health, coins, building everything, card previews, time scale from 0.25x to 8x, "simulate to wave N", audio test bench, and live wave data. Every cheat sets `G.cheated`, which is logged and blocks the leaderboard. The autopilot in `cheats.ts` (`autopilotDir`) walks at the enemy closest to the castle and holds at `0.8 * sword range`.

## 1.4 Data model

`GameState` in `types.ts` is one flat object of arrays and records:

| Field group | Contents |
|---|---|
| Identity and time | `t`, `difficulty`, `over`, `built`, `cheated`, `cardsOn` |
| Player | `player`: position, `coins`, `swordDmg`, `bowDmg`, `speed`, cooldowns, facing, `weapon`, `attackT`, `target` |
| Castle | `base {hp, max}`, `castleLevel` 1..5 |
| Entities | `enemies`, `drops`, `shots`, `buildings`, `pads`, `helpers`, `props`, `solids` |
| Wave state | `wave`, `waveTimer`, `spawnLeft`, `spawnTimer` |
| Economy | `towerMult`, `transferAcc`, `helperLevels` |
| Interaction | `padDwellId`, `padDwell` |
| Cards | `cards` (counts per id), `mods` (17 numbers), `offer`, `cardsPending` |
| Diagnostics | `stats`, `events`, `dev` |

Nothing persists. There is no save file, no run resume, no profile beyond six `localStorage` keys (`sg-lang`, `sg-diff`, `sg-name`, `sg-muted`, `sg-music`, `sg-seen-version`, plus `sg-player` and `sg-pending-logs`). Closing the tab ends the run.

`WaveLog` is the balance instrument: per wave it records the counter deltas (`earned` by source, `spent` by pad type plus reroll, `kills` by source, `baseDamage`, `spawned` by kind), the end of wave snapshot (`baseHp`, `coinsHeld`, `tablesLoot`, `groundCoins`, `enemiesAlive`, `enemyHp`, `enemyValue`), the tower list as `A5 A3 C2`, `towerMult`, helper counts, player damage, repeatable pad levels and the card summary. That schema is the most valuable thing in the repo after the simulation itself, because it is what the balance work is built on.

## 1.5 The balance model

Health and income are two separate curves, and the gap between them is the game's difficulty.

```
waveHp(w, d)   = 3 * grow^min(w,15)-1 * mid^max(0, min(w,30)-15) * late^max(0, w-30)
lootHp(w)      = 3 * 1.15^min(w,25)-1 * 1.12^max(0, w-25)
enemyValue(w)  = max(2, round(lootHp(w)^0.8 * DIFFICULTY[d].loot))
waveCount(w,d) = round((4 + 2w) * DIFFICULTY[d].count)
```

with `grow / mid / late / count / loot / clearHeal` = 1.21 / 1.20 / 1.22 / 1.4 / 0.9 / 0.12 on Normal, 1.22 / 1.21 / 1.23 / 1.45 / 0.85 / 0.08 on Hard, 1.24 / 1.23 / 1.25 / 1.6 / 0.8 / 0.04 on Nightmare.

Worked numbers on Normal:

| Wave | Enemy HP | Coins per warrior | Enemies in wave | Total wave HP |
|---|---|---|---|---|
| 1 | 3 | 2 | 8 | 24 |
| 10 | 17 | 6 | 34 | 578 |
| 20 | 108 | 18 | 62 | 6,696 |
| 30 | 667 | 50 | 90 | 60,030 |

Income per point of enemy health falls about 7.6% per wave (health grows 1.21x, loot grows 1.15^0.8 = 1.118x). That is the intended pressure: towers must get relatively stronger through levels, the forge and cards, or the line collapses. The boss multiplier of 6 arrives every fifth wave on top of that, and `CLAUDE.md` records that 17 of 27 real games ended on a boss wave.

The rest of the tuning is one multiplicative pile: tower level (`1.35^(lvl-1)` damage, `0.92^(lvl-1)` cooldown), forge (`1.25^n` on everything), Power (`1.4^n` on the hero), cards (up to `+20%` per archer card, three stacks), and difficulty loot. `CLAUDE.md` is explicit that this pile is unstable: "small changes go from losing at wave 30 to never losing", which is why every card value was halved once and the repeatables capped at 3.

Documented measurements, all from `CLAUDE.md`, autopilot runs of six to eight games:

| Build | Nightmare median | Hard median | Normal median |
|---|---|---|---|
| v0.4.1 | 23 | 33 | bimodal 38 to 41 or 66 to 75 |
| v0.5.0 | ~32 (25 to 52) | ~37 | ~66 (41 to 70) |
| v0.6.0 | 29 (26 to 34) | ~34 (31 to 38) | ~55 (38 to 67) |
| Real players, v0.3 to v0.4.0, 27 games | 15 | 15 | 20 |
| Target for humans | ~15 | ~20 | ~30 |

The gap between the autopilot and humans (29 versus 15 on Nightmare) is the single most important balance fact in the repo. The autopilot collects perfectly and buys badly; humans collect badly and buy reasonably. Any new content has to be measured on both, and the port is the chance to make that measurement exact instead of statistical, because a seeded simulation gives identical runs.

## 1.6 Verdict

**Well built, keep it.**

- The pure simulation boundary is real, not aspirational. `sim.ts` does not import Three.js or touch the DOM, and `config.ts` genuinely holds the tuning. That is what makes a port a translation instead of a rewrite.
- The event queue with a single consumer per frame is simple and it works. No signal spaghetti, no ordering surprises.
- Performance work is specific and measured: `mergeParts`, `bake` with a cache, `instanced` scattering, sector splitting for the forest, off screen enemy culling, the custom label renderer, the 10 ms frame limiter, shadows every second frame. Each one has a comment explaining the measurement that motivated it. That is unusually disciplined for a game this size.
- The instrumentation is the strongest part. `WaveLog` plus `stats.ts` plus the dev log plus production telemetry means balance decisions were made on data. Most hobby tower defense games never build this.
- The balance has a coherent shape: exponential health, slower exponential income, a multiplicative upgrade pile, and a documented instability that the author worked around with caps.

**Fragile.**

- `Math.random()` in six places in the simulation. No seed, no replay, no exact A/B testing. Every balance conclusion is a median over runs, and a single change can look like a 10 wave swing from noise.
- `step()` returning early on a card offer stops `G.t`. Any future timed system (cooldowns, buffs with durations, daily events) inherits a clock that lies.
- O(n²) enemy separation and O(n²) helper collision. Fine at 60 enemies, quadratic at 200.
- Gameplay constants leak out of `config.ts` into `sim.ts`: the 6 coin split cap in `killEnemy`, the `max(15, left * 1.6)` payment rate, the `max(20, table * 2.5)` table rate, the `0.75` gap in `placeProps`, the 2.8 tiles of the mage. Tuning them means reading `sim.ts`.
- The pad layout is 26 hand written coordinates with hand written costs and unlock counts. It is content pretending to be configuration, and it is why progression is a straight line.
- Card one off effects are five `if` branches in `pickCard`, separate from the data in `CARDS`. Adding a card means editing two files in two styles.
- No save. A phone call kills a 20 minute run.
- Spanish and English strings live in one 352 line file, fine now, awkward at four languages.

**Would not survive the port, and should not be ported.**

- The DOM and CSS2D label layer, the CSS HUD, the pointer capture joystick, `screenToWorld`, `bake`, `mergeParts`, `instanced`, and the WebAudio synthesis. All of them are workarounds for browser limitations that Godot does not have, or have direct Godot equivalents that are better.
- The `advance()` and `game()` console hooks. A headless simulation runner replaces them and is strictly more useful.
- The Vite `/__log` plugin. Replaced by a headless run that writes JSON directly.

---

# Part 2: the Godot 4.7.2 port plan

## 2.1 The engine facts that shape this port

Checked against the sources listed in section 0. Each one changes a decision below.

| Fact | Consequence |
|---|---|
| C# projects cannot export to the web in Godot 4 (4.7 web export docs). C# on Android and iOS is still experimental. | The port is GDScript. This is not a preference, it is the only option that covers both targets. |
| The Compatibility renderer is the only renderer on the web, because web is WebGL 2 only. Forward+ and Mobile do not run there. | All materials and shaders must be written for the Compatibility feature set. Android can use Mobile, but then the two builds diverge, so plan on Compatibility for both unless profiling says otherwise. |
| Web export is single threaded by default since 4.3 and needs no COOP/COEP headers. Threaded export needs cross origin isolation, which forbids third party requests. | Stay single threaded on web. That keeps the Supabase leaderboard and telemetry calls working from the same page. The cost is audio latency and a main thread physics loop. |
| `Camera3D.projection = PROJECTION_ORTHOGONAL` with `size` and `keep_aspect` (`KEEP_WIDTH` / `KEEP_HEIGHT`) reproduces the orthographic frustum exactly. | The `resize()` formula from `view.ts` transfers one to one. |
| `AnimationTree` with `AnimationNodeBlendTree`, a `Blend2` node and Edit Filters with Enable Filtering is the supported way to layer a clip onto part of a skeleton. | The waist-up slash (`Character.upperBody` in `assets.ts`) maps to a filtered `Blend2` or a filtered `OneShot`, not to a hand built clip. |
| `DisplayServer.get_display_safe_area()` is implemented on Android and iOS only. | The mobile HUD needs a safe area margin script, gated on `OS.has_feature("mobile")`. |
| Android export needs OpenJDK 17, Android SDK build tools 35.0.1, platform 35, NDK r28b and CMake 3.10.2.4988404, or the on device editor with the Godot Android Build Environment for Gradle builds. | Budget a day for toolchain setup before the first APK. AAB for Play requires a Gradle build and a release keystore. |
| Godot 4.7 added `Control` offset transforms and HDR output, and made the Android build environment stable. | `offset_transform_enabled` plus `offset_transform_position` / `offset_transform_scale` animate a control inside a container without the container resetting it on the next layout pass, which is what the CSS transitions in `style.css` do today. |

## 2.2 Architecture mapping

One row per existing concern. "Keep the logic" means translate the function almost literally; "replace" means the Godot version is a different shape.

| Today | Godot 4.7.2 | Verdict |
|---|---|---|
| `src/config.ts` (247 lines of constants and formulas) | `res://data/balance.tres`, a custom `Resource` class `Balance` with `@export` fields grouped by category, plus `res://sim/balance.gd` holding the static formulas `wave_hp()`, `loot_hp()`, `enemy_value()`, `wave_count()`, `enemy_stats()`, `pick_enemy_kind()` | Keep the logic, move the data into a Resource so it is editable in the inspector and diffable as text |
| `types.ts` `GameState` | `res://sim/sim_state.gd`, a `RefCounted` with typed fields (`Array[Enemy]`, `Array[Drop]`, ...) | Keep the shape |
| `types.ts` entity interfaces | One small `RefCounted` per entity: `enemy.gd`, `drop.gd`, `shot.gd`, `building.gd`, `pad.gd`, `helper.gd`, `prop.gd`, `solid.gd`, each with `class_name` | Keep the shape, typed arrays instead of plain arrays |
| `types.ts` `GameEvent` union | `sim_state.events: Array[Dictionary]` with a `type` string, same nine variants | Keep the array. Signals are worse here: ordering across many emitters is unclear and `View` needs to drain a queue anyway |
| `sim.ts` `createGame()` | `SimState.new(difficulty: String, rng: RandomNumberGenerator)` | Keep, plus the seeded RNG argument |
| `sim.ts` `step()` | `Sim.step(state, dt, dir)` called from `SimRunner._physics_process(delta)` | Keep, split the body into the same seven functions |
| `sim.ts` `placeProps`, `avoidSolids`, `solidCore`, `solidGap`, `waypoint`, `crossesCastle` | Same names in `res://sim/collision.gd` as static functions | Keep, these are the fiddliest 150 lines in the project and they work |
| `sim.ts` `updateWaves` ... `updateHelpers` | `res://sim/waves.gd`, `player_sim.gd`, `enemies.gd`, `towers.gd`, `projectiles.gd`, `drops.gd`, `helpers.gd` | Keep, one file per system, same call order |
| `sim.ts` `autoplay` and `cheats.ts` `autopilotDir` | `res://sim/autopilot.gd` | Keep, and use it as the balance harness |
| `main.ts` `frame()` accumulator | `_physics_process(delta)` with `physics/common/physics_ticks_per_second = 60`; rendering in `_process` | Replace. Godot already runs a fixed physics step; the accumulator, the 10 ms limiter and the `dt` snap all disappear |
| `main.ts` `screenToWorld()` | `Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, camera_yaw)` then normalized | Replace with one line |
| `main.ts` HUD with `setText` / `setStyle` DOM caching | `Control` nodes with a `Hud` script that assigns only when the value changed (same guard, cheaper to write) | Keep the idea, different plumbing |
| `view.ts` `View` | `res://scenes/world.tscn` with `world.gd`, one child `Node3D` per entity class under a pool root | Keep the sync functions, they are the design |
| `view.ts` per id `Map`s | `Dictionary` from int id to `Node3D`, or `get_node_or_null` on a pooled child index | Keep |
| `view.ts` `buildWorld()` scenery | `MultiMeshInstance3D` per species per sector, or a single `MultiMeshInstance3D` per species with `visible_instance_count` | Keep the layout logic, replace the drawing |
| `view.ts` `updateCoins()` | one `MultiMeshInstance3D` with `instance_count` 4000 and `visible_instance_count` set per frame | Keep |
| `view.ts` `puffs()` dust | `GPUParticles3D` with a small mesh, or keep the instanced quads | Replace, it is 30 lines of code for something built in |
| `view.ts` `orbit` title camera | a `Camera3D` on a `Node3D` pivot, rotated in `_process` | Keep the behaviour |
| `labels.ts` `LabelRenderer` | `Label3D` with `billboard = BILLBOARD_ENABLED`, `fixed_size = true`, `no_depth_test = true`, `outline_size`, for world labels; a `Control` overlay with `camera.unproject_position()` for anything that must be crisp UI (the coin counter over the stack) | Replace, but keep the "only write when changed" rule |
| `assets.ts` `loadAssets` | the glTF importer, no runtime loading | Replace |
| `assets.ts` `Character` | `res://scenes/units/character.tscn`: imported scene + `AnimationPlayer` + `AnimationTree` + `Skeleton3D` + `BoneAttachment3D` for weapons | Replace |
| `assets.ts` `mergeParts` | import time: nothing to do, Godot keeps the mesh structure; if the piece count hurts, merge in Blender or at load with `ArrayMesh` | Replace |
| `assets.ts` `bake()` | a `@tool` script `res://tools/merge_static.gd` that merges a subtree into one `ArrayMesh` per material and saves a `.res`, run once per tower level and castle level | Replace, same purpose |
| `assets.ts` `instanced()` | `MultiMeshInstance3D` | Replace |
| `kit.ts` `makeKnight`, `makeEnemy`, `makeTower`, `makeCastleK`, `makeHutK`, `makeDogK`, `makeWorker` | `res://scenes/units/*.tscn` authored in the editor, with a `unit_factory.gd` for the parameterised ones (tower level 1..7, castle level 1..5, hut level 1..5, kennel level 1..5) | Replace with scenes. This is the biggest authoring task in the port |
| `kit.ts` `aimCrossbow` (procedural arm pose) | a small `SkeletonModifier3D` or direct bone pose in `_process` (`Skeleton3D.set_bone_pose_rotation`) | Keep the math, different API |
| `models.ts` pads, tables, kennel, coin | `@tool` scenes using `BoxMesh`, `CylinderMesh`, `PrismMesh`, or the same procedural build in GDScript; the pad frame becomes one `ArrayMesh` built once and shared | Replace |
| `debugDraw.ts` | `MeshInstance3D` with an `ImmediateMesh`, `clear_surfaces()` per frame | Replace |
| `audio.ts` `Sound` | pre-rendered `AudioStreamWAV` / `AudioStreamMP3` assets, `AudioStreamPlayer` for UI and `AudioStreamPlayer3D` for world sounds with `max_distance` and `unit_size` | Replace. Do not port the DSP (see 2.8) |
| `music.ts` `Music` | one `AudioStreamOggVorbis` with a loop point, played by a single `AudioStreamPlayer` | Replace. Same reason |
| `i18n.ts` | `TranslationServer`, CSV import to `.translation`, `tr()` in scripts, `set_locale()` | Replace the plumbing, keep the 128 keys verbatim |
| `news.ts` | the same tiny Markdown parse in GDScript, rendered into a `RichTextLabel` | Keep the parser, replace the DOM |
| `leaderboard.ts` | `HTTPRequest` + `JSON.parse_string`, identical URLs and headers | Keep |
| `telemetry.ts` | `HTTPRequest`, plus `JavaScriptBridge.eval` calling `navigator.sendBeacon` on web for the closing event | Keep the schema, different transport |
| `devlog.ts` + the Vite plugin | a headless `sim_bench.tscn` run with `--headless` that writes JSON to `user://logs/` | Replace, and it becomes the main balance tool |
| `dev/panel.ts` | a `CanvasLayer` debug overlay scene, gated on `OS.is_debug_build()` | Replace |
| `index.html` + `style.css` (364 lines of CSS) | `res://scenes/ui/hud.tscn`, `title.tscn`, `cards.tscn`, `gameover.tscn`, `board.tscn`, `news.tscn`, plus a `Theme` resource | Replace |
| `supabase/schema.sql` | unchanged, it is server side | Keep |

## 2.3 Project layout

```
project.godot
data/
  balance.tres               # Balance resource, all tuning
  waves.tres                 # optional split if balance.tres gets big
  heroes/*.tres              # part 3
  cards/*.tres               # part 3 if cards move to data
scenes/
  main.tscn                  # boots to title, owns the state machine
  title.tscn
  world.tscn                 # 3D root: ground, scenery, pools, camera rig
  ui/hud.tscn, cards.tscn, gameover.tscn, board.tscn, news.tscn, debug_panel.tscn
  units/character.tscn, tower.tscn, castle.tscn, hut.tscn, kennel.tscn, pad.tscn, table.tscn, coin.tscn
  units/enemies/*.tscn       # warrior, minion, bat, mage, boss
sim/
  sim_state.gd, sim.gd, balance.gd, collision.gd, waves.gd, enemies.gd, player_sim.gd,
  towers.gd, projectiles.gd, drops.gd, helpers.gd, cards.gd, stats.gd, autopilot.gd
render/
  world.gd, scenery.gd, units.gd, labels.gd, coins.gd, camera_rig.gd, debug_draw.gd
services/
  leaderboard.gd, telemetry.gd, save.gd, settings.gd
ui/
  hud.gd, cards.gd, title.gd, gameover.gd, board.gd, news.gd, safe_area.gd
tools/
  merge_static.gd            # @tool, bakes merged ArrayMesh per assembled building
  bench_runner.gd            # headless balance harness
```

Autoloads, kept to four: `Game` (holds the current `SimState` and the run lifecycle), `Services` (leaderboard, telemetry, save), `Sfx` (audio pool and the event to sound mapping), `Loc` (locale helpers wrapping `TranslationServer`).

Do not autoload the renderer. The world scene owns it, and it should be replaceable by a headless bench with no changes to the simulation.

## 2.4 Camera, and the 3D versus 2D question

**Keep 3D with an orthographic camera.** Reasons, in order of weight:

1. All 155 assets are 3D with skeletal animation. A 2D port means baking 8 character rigs times about 6 clips times 8 directions, and then the towers can no longer rotate their heads toward targets, the flags stop waving, and the five castle levels have to be re-rendered from scratch.
2. The look depends on real shadow casting from a directional light and on the Kenney kits' flat shaded geometry. Reproducing it in 2D is a redraw, not a port.
3. Godot's orthogonal `Camera3D` gives the exact same projection, so the existing `resize()` maths and the 45 degree yaw transfer unchanged.

The one case for 2D is a web build that has to hold 60 fps on a five year old Android phone. Measure first: the JS build runs 120 to 600 draw calls and that is what the author fought. In Godot with `MultiMeshInstance3D` scenery, the same scene should land lower, but the per enemy skinned mesh is the risk, not the scenery.

Camera setup, matching `view.ts`:

- A `CameraRig` node (plain `Node3D`) holding a `Camera3D`. `Rig` position = `Vector3(player.x, 0, player.y)` lerped at `delta * 6`, exactly as `updateCamera` does.
- `Camera3D.position = rig.position + Vector3(12, 14, 12)`, then `look_at(rig.position)`. That is the same 45 degree yaw and 39.5 degree elevation as the Three.js offset.
- `projection = PROJECTION_ORTHOGONAL`, `size = 2 * half_h` with `half_h = max(6.5, 5.2 * h / w)` recomputed on `get_viewport().size_changed`, `keep_aspect = KEEP_HEIGHT`, `near = 0.1`, `far = 200`.
- Zoom (`setZoom`) becomes `size /= zoom`.
- Title orbit: rotate the rig's yaw in `_process`, keep the same elevation and the same 3 unit backward offset the title screen uses.
- `DirectionalLight3D` as a child of the rig at a fixed local offset, so it follows the player exactly like `sun.position.set(tx - 6, 16, tz + 4)`.

## 2.5 Asset pipeline

Import:

1. Drop the existing `public/models/<pack>/*.glb` tree into `res://assets/models/<pack>/` unchanged. Godot's glTF importer reads GLB, including the KayKit `.gltf` files if their buffers and textures come along, so prefer converting those two weapons to GLB first with the repo's own `tools/fbx2glb.mjs` sibling script pattern.
2. Per model, set the import defaults: `Root Type = Node3D` (or `Skeleton3D` for characters), `Import Animations = true`, `Animation > Storage = Files` (`.res`) so animation libraries are diffable and reusable, `Generate LODs` off for now, `Shadow Casting = On`.
3. Scale: the JS applies scales in code (Rogue 0.46, skeleton 0.44, minion 0.4, boss 0.8, bat 0.0016, wolf 0.19, peon 1.25, towers 0.95, castle 0.72). Keep those numbers as a constant table in `unit_factory.gd` and apply them to the scene root, so a future art change is one number, not a re-import.
4. Materials: force `metallic = 0`, `roughness >= 0.75` on every imported material, matching `loadAssets`. For the Nature Kit, remap the pastel palette through the same `NATURE_COLORS` table. Godot's importer supports per project material overrides, but the cleanest path is one `StandardMaterial3D` per pack material saved as a `.tres` and assigned in the scenes.
5. Compression: for Android use ETC2/ASTC VRAM compression on the one shared `colormap.png` per pack. For web, leave the textures uncompressed at import and let the exporter's Brotli handle the pck; VRAM compression on web costs download size for no gain on modern mobile GPUs.

Merging and instancing, which is where the JS build did most of its performance work:

- Static assembled buildings (towers by level, castle by level, hut by level, kennel by level) get a `@tool` bake: assemble the pieces in the editor, run `merge_static.gd`, which walks the subtree, buckets meshes by material, merges each bucket into one `ArrayMesh` with `SurfaceTool` or `ArrayMesh.add_surface_from_arrays`, and saves `res://assets/baked/tower-archer-3.res`. That is `bake()` with a cache, done at author time instead of at load.
- Scenery uses `MultiMeshInstance3D`. Keep the sector split from `buildWorld`: 12 angular sectors, 3 species each, so frustum culling can throw away most of the forest. One `MultiMesh` per species per sector, `instance_count` set once, `visible_instance_count` left alone.
- Characters are the risky part. Godot has no instanced skinned mesh. Options, in order: (a) pool `Node3D` scenes with `AnimationPlayer` and accept the node count, since a big wave is 60 to 90 enemies and only on screen ones animate (port the `onScreen` cull); (b) share one `Skeleton3D` per enemy kind with `MultiMesh` plus a vertex animation texture, which is a large engineering detour; (c) reduce enemy counts and raise health. Start with (a) and profile with `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)`.
- Shadows: keep `cast_shadow = ON` for characters and towers, `OFF` for deep forest and grass. On mobile, set `directional_shadow_mode = ORTHOGONAL` (one split), drop the directional shadow atlas size to 1024, and keep `directional_shadow_max_distance` near 40 so the 34 unit wide play area stays sharp. Godot does not expose the "reuse the shadow map for N frames" trick that `shadowEvery` does, so get the same saving by shrinking the atlas and turning off casting on anything decorative.

## 2.6 Simulation, determinism, and why it matters more than anything else

Port `step()` literally, function for function, in the same order. Two changes.

**1. Seeded RNG.** Replace every `Math.random()` in the simulation with one `RandomNumberGenerator` owned by the state:

- `placeProps`: prop angle, radius, rotation, scale.
- `pickEnemyKind`: the type roll.
- `spawnEnemy`: spawn angle.
- `enemyStats`: the speed jitter `0.9 + rand * 0.25`. This one is subtle, see the traps in 2.15.
- `killEnemy`: coin scatter angle and speed.
- `drawHand`: the weighted pick and the "avoid" filtering.

Then a run is a function of `(seed, difficulty, input timeline)`. That gives exact replays, exact balance A/B tests, and a bug report that can be reproduced from a seed and a wave number. This is the single highest value change in the whole port, and it is about 40 lines of work.

**2. A headless bench.** `res://tools/bench_runner.gd`, run as `godot --headless --script tools/bench_runner.gd -- --runs 8 --difficulty hard --seed 1`. It creates a state, drives it with `Sim.step(state, 1.0/60.0, autopilot_dir(state))` in a loop, and prints and saves the same `WaveLog` JSON that `stats.ts` produces today. With a seed it reports the exact wave of death per run and the per wave counters, so a card or curve change is measured in one command instead of six browser sessions. Keep `scripts/clean-log.mjs` as the schema reference and port its field whitelist so old logs and new ones compare.

Keep the event array. In GDScript, an `Array[Dictionary]` of nine event types drained once per frame is fine and preserves ordering. Expose `SimBus` signals (`enemy_died`, `built`, `base_hit`) only for the UI layer to subscribe to, and never for anything the simulation reads.

## 2.7 UI layer

The HUD in `index.html` is four regions: coins left, wave and countdown and card icons centre, castle HP right, sound and music buttons top right, plus the help line, the joystick, the card overlay, the game over panel, the leaderboard and the news panel.

In Godot:

- One `CanvasLayer` named `Hud`, containing a `SafeArea` `MarginContainer` (see 2.12) with a `HBoxContainer` of three `PanelContainer`s matching the current layout. `Label` nodes for the numbers, a `TextureProgressBar` for the castle HP, `TextureButton`s for mute and music.
- Cards: a bottom sheet `PanelContainer` with three big `Button`s (each with icon, name, rarity colour, description, owned count) and a reroll button. `Control.offset_transform_*` in 4.7 gives the slide in animation without fighting the container layout, which is exactly the CSS transition it replaces. It defaults to off, so `offset_transform_enabled = true` has to be set first.
- Game over: the summary line, a `LineEdit` for the name (max 16, same `cleanName` filter), the top ten `ItemList`, and the two buttons.
- World labels: `Label3D` for pad costs, tower stars, table amounts, damage numbers, floating text. Set `billboard = BILLBOARD_ENABLED`, `no_depth_test = true`, `fixed_size = true` for readability at any zoom, `outline_size` for the black edge, `pixel_size` tuned per label class. Health bars: a `Sprite3D` with a 1x1 white texture and `scale.x` driven by the ratio, or a two quad shader if the sprite count hurts.
- The one thing that does not map cleanly: `Label3D` does not do text layout, so the two line pad label (icon, cost, name) becomes either three stacked `Label3D`s or one `Label3D` with a newline and centred alignment. The latter is fine.
- Keep the "write only when the value changed" guard from `main.ts` and `view.ts`. In Godot, setting a `Label.text` marks it dirty and queues a redraw, so the guard still saves work at 200 labels.

## 2.8 Audio

Do not port the synthesis. `audio.ts` is a 20 case WebAudio DSP graph and `music.ts` is a Karplus-Strong scheduler; both depend on precise sample scheduling that a single threaded web export handles badly (the 4.3 web export article documents garbled audio on single threaded builds for exactly this kind of streaming).

Plan:

1. Run the existing synth once, offline, in Node with an `OfflineAudioContext` shim or by extracting the math, and export every `SfxName` as a `AudioStreamWAV` (mono, 44.1 kHz, 16 bit). That is 20 effects plus the five sample variants of the nine groups the code loads, so 65 files. Do not bother with the two unused groups. Total budget: well under 1 MB, since the current MP3 set is 0.24 MB.
2. Render the 16 bar `SONG` from `music.ts` to one OGG loop with a loop point at bar 0. If variation is wanted later, render the intro-less and intro variants as two streams, which is what `INTRO_BARS` does today.
3. Playback: `AudioStreamPlayer` for music and UI; `AudioStreamPlayer3D` for world sounds with `max_distance = 14` (the `HEAR_RANGE`), `unit_size` tuned so the falloff matches `volAt()`, and `attenuation_model = INVERSE_DISTANCE`. Keep `MIN_GAP` as a `Dictionary` of last play times and `MAX_VOICES` as a pool of 14 players, because Godot will happily start 90 death sounds at once.
4. Bus layout: `Master`, `Sfx`, `Music`, with `Sfx` gain persisted in `user://settings.cfg` (`sg-muted`, `sg-music` equivalents).
5. If procedural variation is genuinely wanted later, `AudioStreamGenerator` exists, but treat it as a web risk, not a default.

## 2.9 Save and load

New capability, and the cheapest win in the port for a phone game.

- `SimState` is plain data, so `to_dict()` and `from_dict()` are mechanical. Save at wave boundaries (the state between waves is small: pads, buildings, helpers, cards, castle, coins, and the prop list).
- Format: `JSON.stringify` of the dict into `user://run.json`, or `FileAccess.store_var` for a binary blob. Use JSON, it debugs better and the file is small.
- Keep the seed and the wave number in the file, so a resumed run is reproducible for bug reports.
- Settings in `user://settings.cfg` via `ConfigFile`: language, difficulty, name, mute, music, last seen version. That is the seven `sg-*` keys.
- On mobile, save on `NOTIFICATION_APPLICATION_PAUSED` and `NOTIFICATION_WM_CLOSE_REQUEST`, and again at every wave end. Do not try to save mid wave on a phone that is being killed by the OS; the wave boundary is enough.

## 2.10 Leaderboard and telemetry

Keep `supabase/schema.sql` exactly as it is. The rules are the security boundary and they are already right.

- `services/leaderboard.gd`: one `HTTPRequest` node per call (or one reused with a queue), `request(url, headers, HTTPClient.METHOD_GET, "")`. URLs identical to `topScores`, `rankOf`, `submitScore`, including `Prefer: count=exact` and reading `content-range`. Timeout 8 s, matching the `AbortController`.
- Config: `res://config/supabase.cfg` with `url` and `key`, exported as a resource so it ships in the pck. On web that is the same exposure as the JS bundle today, which the schema already assumes.
- CORS: PostgREST answers preflight and allows the origin, so a web export can call it directly, as the JS build does today. This only stays true while the web export is single threaded, because cross origin isolation would block it.
- Telemetry: same row shape, `HTTPRequest` POST. The closing event is the problem: `keepalive` has no `HTTPRequest` equivalent, and a web page that is closing will drop the request. Use `JavaScriptBridge.eval("navigator.sendBeacon(...)")` on web (`OS.has_feature("web")`), and on Android send the `left` row on `NOTIFICATION_APPLICATION_PAUSED`, which fires reliably before the process is killed.
- Keep the wave/over/left event set and the `data` payload exactly, so the existing `logs/remote` history stays comparable with new data. That is worth more than any improvement to the schema.

## 2.11 i18n and news

- Convert the two dictionaries in `i18n.ts` to a CSV with `keys,en,es`, import as translations, and call `TranslationServer.set_locale()`. `tr("hud.wave")` in scripts, and the same `{n}` interpolation becomes `tr("hud.wave").format({"n": wave})` or Godot's own `%s` formatting. Pick one and use it everywhere, because mixing them is how translations break.
- `OS.get_locale()` replaces the `navigator.language` sniff. `sg-lang` becomes a key in `settings.cfg`.
- The 128 keys should be copied verbatim. Renaming them during the port means the two builds cannot be diffed against each other for missing strings.
- `news.ts` keeps working as a GDScript parser over the two changelog files, but the output target becomes `RichTextLabel` with BBCode instead of escaped HTML. The subset it understands (h2, h3, list items, bold, links) maps to BBCode one to one.

## 2.12 Mobile and web export

Android:

- Toolchain: OpenJDK 17, Android SDK with build tools 35.0.1, platform 35, NDK r28b, CMake 3.10.2.4988404, per the 4.7 export page. Set the SDK path and debug keystore in Editor Settings.
- Renderer: Mobile for the APK, because it is the default on mobile and it gives better quality per watt than Compatibility on hardware with Vulkan. If the two builds must match visually, force Compatibility everywhere and accept the plainer lighting.
- Orientation: portrait locked, `display/window/handheld/orientation = portrait`, with the HUD in a safe area container that reads `DisplayServer.get_display_safe_area()` on `OS.has_feature("mobile")`.
- Performance settings that matter on a mid range phone: `Engine.max_fps = 60` (not unlimited, it heats the device), `physics_ticks_per_second = 60`, `rendering/anti_aliasing/quality/msaa_3d = disabled` (orthographic flat shaded geometry does not need it, and the JS build never used post AA either), `rendering/lights_and_shadows/directional_shadow/size = 1024`, and `textures/vram_compression/import_etc2_astc = true`.
- Release: AAB needs a Gradle build and a release keystore (`keytool -genkey`), keystore password and key password must match. Note the 4.7 addition: the on device Android editor with the Godot Android Build Environment can do Gradle builds without a desktop SDK install, which is a plausible path for a solo developer on Windows.

Web:

- Export with Compatibility, single threaded (default), HTTPS only. No COOP/COEP needed, which is what keeps the Supabase calls working.
- Expect the pck to be dominated by the GLB models (8.12 MB raw) and the audio (under 1 MB after re-rendering). Turn on Brotli and consider dropping the deep forest species count on the web preset.
- Turn on PWA if offline play matters; it also gives a service worker path if threads are ever needed later.
- Known web costs, from the docs: no threads means main thread physics and higher audio latency. Since the simulation is 1 to 2 ms per step in JS, and GDScript is not faster, budget for that by keeping enemy counts at or below the current curve.

## 2.13 Build order

Six phases. Each one ends with something runnable, and the first two are where the risk is.

**P0, the spike (2 to 3 days).** One scene: orthogonal camera at the exact offset, ground plane, one imported skeleton walking toward a point, one tower that fires a placeholder box at it, and the joystick moving a second skeleton. Done when the camera framing matches a screenshot of the JS build side by side at 375x812 and 1280x720. This proves the camera maths, the import scale convention, the animation import and the input to world direction conversion, which are the four things most likely to be wrong.

**P1, the simulation and the bench (1 week).** Port `balance.gd`, `sim_state.gd`, `collision.gd` and the seven update functions, plus `autopilot.gd` and `bench_runner.gd`. No rendering beyond debug shapes. Done when the bench reproduces the documented autopilot medians within a wave or two: Nightmare around 29, Hard around 34, Normal around 55 on 6 runs each. That is the acceptance test for the whole port, and it validates the balance maths, the RNG, the collision code and the economy at once.

**P2, the world (1 to 2 weeks).** Scenery with `MultiMeshInstance3D`, pads, tables, coins, towers by level, castle by level, hut and kennel, the label layer, the enemy pools with the on screen cull, and the death animation. Done when a full game runs with no UI except a coin and wave number, and the draw call count on a mid range phone is at or under the JS build's 120 to 600.

**P3, the interface (1 week).** HUD, card sheet, title, game over, leaderboard, news, difficulty picker, language picker, safe area. Done when a run can be started, played to a boss card pick, lost, scored and submitted from a phone.

**P4, audio and settings (3 to 4 days).** Render the 65 sounds and the music loop, wire the event to sound mapping, add the three buses, settings persistence, mute and music buttons.

**P5, mobile polish and shipping (1 week).** Portrait layout pass, thumb reach, frame pacing, thermal test on a real mid range phone, Android APK then AAB, web export, PWA, and the store assets. This is also where the touch specific design changes from Part 3 land if they are approved.

**P6, deferred.** Save and resume, seeded daily runs, and any Part 3 content. All of it depends on P1 and P2 being clean, none of it blocks shipping.

What can ship independently: P1's bench is useful on its own as the balance tool for the current JS game, because it can be written against the existing TypeScript first if that is easier. P5's web build can ship before the Android build if the store review drags.

## 2.14 What to rewrite rather than port

- **Audio synthesis** (`audio.ts`, `music.ts`): pre-render, do not translate the DSP.
- **The label renderer** (`labels.ts`): `Label3D` plus a projection overlay, not a port of the DOM trick.
- **The joystick** (`input.ts`): Godot touch events, not pointer capture and CSS transforms.
- **`screenToWorld`**: one vector rotation.
- **`bake`, `mergeParts`, `instanced`**: author time merges and `MultiMeshInstance3D`.
- **The HUD and every screen** (`index.html`, `style.css`): scenes and a theme.
- **The frame loop** (`main.ts` `frame`): `_physics_process` and `_process`.
- **`advance()` and the console hooks**: a headless bench.
- **The Vite log plugin**: the bench writes JSON itself.
- **`import.meta.env.DEV` gates**: `OS.is_debug_build()` and export feature tags.

## 2.15 Traps that will cost time

1. **Model facing.** Three.js code does `rotation.y = atan2(dx, dy)` because the models face +Z. Godot's forward is -Z, so the same expression points them backwards. Either add `PI`, or use `look_at(target)` with `use_model_front = false`, and check one enemy and one tower head before writing any of it into a shared helper. Budget two hours, and put it in a single function `face_towards(node, target)` so it is fixed once.

2. **Integer division and rounding.** `waveHp` is `3 * pow(...) * pow(...)`, and `enemyStats` does `Math.ceil`, `Math.round` and `Math.max`. In GDScript, `int / int` truncates, `ceil()` returns a float, and `round()` rounds half away from zero while JS rounds half up. Every one of those changes a balance curve slightly. Port with explicit `float()` casts and `ceili()` / `roundi()`, then compare the bench output against the JS numbers at waves 1, 10, 20 and 30. If the HP at wave 20 is 107 instead of 108, the curve drifted.

3. **`enemyStats` inside `logWave`.** `stats.ts` calls `enemyStats` again when writing the log, to record `enemyHp` and `enemyValue` for the wave. That call also rolls the speed jitter. Once the RNG is seeded, calling it for a log advances the gameplay RNG and changes the run. Split the pure part (`hp_for_wave`, `value_for_wave`) out of `enemyStats` before porting, or the bench will not reproduce.

4. **The card pause.** `step()` returning while `G.offer` is set stops `G.t`. If the port keeps that and later adds any timed buff or tool (Part 3 does), the timer will freeze during card picks and the balance will drift. Decide now: either keep the full stop and never add real time buffs, or make the pause skip simulation but keep a separate `wall_time`. I would keep the full stop for cards and make tools wave based instead of second based.

5. **Per instance material flash.** The JS clones a material per enemy so a hit can flash white. In Godot, cloning a `StandardMaterial3D` per enemy defeats batching and allocates. Use per instance shader parameters (`set_instance_shader_parameter`) with one shader per enemy kind, and drive `emissive` from there.

6. **`AnimationTree` filters.** The waist up slash needs `Enable Filtering` ticked on the `Blend2` or `OneShot` node, and the filter list must be the same 13 bones as `UPPER_BODY` in `kit.ts` (spine, chest, head, both arms, both wrists, both hands, both hand slots). If filtering is off, the legs stop running while attacking, which reads as a bug immediately but is easy to misdiagnose as an import problem.

7. **Per enemy skinned meshes.** 90 enemies with `AnimationPlayer` and shadows is the main performance risk on Android. Port the `onScreen` cull first, before optimising anything else, and measure with the draw call monitor rather than by feel.

8. **Coin instancing.** 4000 instances of a `MultiMeshInstance3D` rewritten every frame is a buffer upload per frame. That is what the JS build does, so it is not a regression, but on mobile it is worth setting `visible_instance_count` and skipping the loop when nothing changed.

9. **Web export and the closing telemetry event.** Covered in 2.10. If it is skipped, the `left` event disappears silently and the "when do people quit" data goes with it.

10. **`Math.random()` left behind.** Grep the ported simulation for `randf()`, `randi()`, `randf_range()` and `shuffle()` at the end of P1 and make sure every one of them goes through the state's seeded generator. One stray call and the bench stops being reproducible, which is worse than not having it.

11. **Import scale drift.** The bat is scaled 0.0016 because it came from FBX in centimetres. If it is re-exported or re-imported, that number has to travel with it. Keep the scale table in one place with a comment per entry saying why.

12. **`Godot 4.7` C# temptation.** If the port starts in C# for the type system, the web build dies at export time. If web is dropped as a target, C# becomes viable and the simulation can be a near copy of the TypeScript. Make that call before P0, not after P3.

---

# Part 3: the design brainstorm

Everything here is tied to a system that already exists, with the file it lands in and what it does to the balance. Costs are engineering days for one person who knows the codebase, including art assembly from the kits already in `FILES`, not including playtesting.

## 3.1 What mobile actually changes

Start from what the current build already does, because it is further along than most browser tower defense games:

- It already ships portrait. The `resize()` formula in `view.ts` guarantees a minimum visible width in portrait instead of cropping, and `docs/screenshots/mobile.jpg` is a 375x812 portrait capture.
- It already has a one thumb control: drag anywhere, the joystick chases the thumb if it slides past 50 px.
- It already fought the two things that kill phone games: draw calls (sector culling, merged meshes, instanced scenery) and DOM cost (the custom label renderer, the shadow every second frame trick, the 10 ms frame limiter).

What it does not do, in order of how much it costs the player:

1. **A run is long.** The schema's own plausibility check says a legitimate run lasts at least `5 + (wave-1) * 18` seconds, so a wave is about 19 s and a 30 wave run is 10 minutes of continuous play with no save. On a phone, that is a run that gets killed by a notification.
2. **Precision standing.** Building requires standing on a 0.85 tile pad (0.6 for upgrade pads) for 0.4 s, then holding until the coins transfer. With a virtual stick and a 6 inch screen, hitting a 0.85 tile target while skeletons push you is the least pleasant part of the game. The JS build mitigates it with the off screen arrow (`updatePadArrow`), which is a symptom.
3. **The card screen is a modal.** It appears mid fight (after a boss dies) and pauses everything. On desktop that is a nice beat. On a phone it is a full screen interruption with three buttons that need reading.
4. **Coin collection is thumb work.** Magnet radius 1.8 tiles, and the ground is littered after a big wave. Chasing coins is the least interesting verb in the game and the one that costs the most thumb time.

## 3.2 Touch, layout, and thumb reach

- **Portrait primary, landscape supported.** Portrait fits the pad ring: the outer ring is at radius 8 tiles and the current portrait frustum is roughly 10 by 22 world units, so the ring fits with margin. Landscape gives 13 tiles of vertical view, which shows less of the ring, so the camera should pull back (`size *= 1.15`) when the aspect goes wide. Do not lock landscape: the current build does not, and the phone screenshot is portrait. *(Superseded by TASKS T6.4, which asks for the lock; `project.godot` sets `handheld/orientation = 1`.)*
- **A fixed joystick zone, not a floating one.** Keep "drag anywhere" but add a visible resting base in the lower left third that fades in on first touch, and a fixed "build" button in the lower right that acts on the nearest affordable pad. The floating stick is good for a 2D runner; for a game where the other thumb needs to hit a button, a stable base is better.
- **Tap to build.** One tap on a pad (or on the build button) walks the hero there automatically and starts the payment. This reuses `autopilotDir`'s "walk to a goal, stop at a distance" logic and removes the hardest input in the game. Keep standing-to-build as well for players who like it, since it is already written.
- **Safe area.** The HUD lives in a `MarginContainer` whose margins come from `DisplayServer.get_display_safe_area()`, gated on `OS.has_feature("mobile")`, minimum 48 units. Without it the wave counter sits under a notch on half the Android phones shipping today.
- **Card sheet, not modal.** Slide the hand up from the bottom as a sheet that covers the lower third, keep the fight visible behind it, and auto pick the left card after 12 s if the player ignores it. The game already pauses, so the auto pick is a safety valve, not a rules change. `Control.offset_transform_*` in 4.7 makes the slide cheap, once `offset_transform_enabled` is set.
- **Haptics.** One short `Input.vibrate_handheld(30)` on castle damage and on a boss death. Two lines, and it is the difference between a phone game and a web page.

## 3.3 Session length: two modes

The wave structure supports this without new systems.

**Raid (new, 3 to 5 minutes).** Five waves, the fifth is a boss, castle health carries over between waves, ends at the boss kill or the castle falling, score is waves plus time. That is the existing wave loop with a stop condition: `WAVES` gets a `raidLength: 5` and `updateWaves` ends the run instead of rolling into wave 6. The boss at wave 5 already exists (`bossEvery`). Cost: 2 days including the result screen. Balance: it uses the same curves, so a Raid run is a slice of a Siege run and needs no separate tuning. This is the mode that gets played on a bus.

**Siege (the current endless run).** Keep it, add resume. A saved run at the wave boundary is the difference between a 10 minute game being playable on a phone and not. Cost: 3 days (2.9 in Part 2).

Optional, cheap, and good for retention: **Daily Siege**, one seed per day shared by everyone, using the seeded RNG from 2.6, with the leaderboard filtered to that day's seed. The leaderboard table needs one nullable column and the schema already has the checks. Cost: 2 days.

## 3.4 Battery, heat, and the frame budget

- `Engine.max_fps = 60` always. Unlimited frame rate on a phone with a simple 3D scene burns battery for nothing.
- A "battery saver" toggle in settings: shadows off, deep forest instances halved, `Engine.max_fps = 30`. The JS build already has the pattern (`shadowEvery`, sector species count).
- Keep the on screen enemy cull from `view.ts`. It is the single biggest win and it is free.
- Do not add post processing. The author's rule ("no post-processing, no particles except dust") is also the correct mobile rule, and the Compatibility renderer on web cannot do most of it anyway.

## 3.5 Core loop changes for a phone

1. **Magnet radius from 1.8 to 2.6 tiles** and pickup from 0.35 to 0.5. Pure thumb relief. Balance effect: none measurable, since the autopilot collects everything anyway and the drop economy is unchanged. If anything it helps humans close the gap to the autopilot's documented 29 versus 15 median.
2. **Tap to build** (3.2). Balance effect: none directly, but it makes the peon and wolf economy reachable, which the data says most players never touch ("the peon brings 21 to 51% of the income when bought, but most players never buy it").
3. **Auto-collect as an upgrade, not a helper.** The peon already does this, badly and expensively (150 coins, capacity 15 at level 1). Consider making the first peon cheap or free at wave 4 as an onboarding beat, which `CLAUDE.md` lists as a pending decision ("make the peon known").
4. **Fewer, bigger waves on mobile.** Wave count is `4 + 2w` times 1.4 on Normal, so wave 10 is 34 enemies. Halving the count and doubling the health gives the same total HP with half the entities, which is the main mobile frame cost. That is a one line change to `WAVES.count` and `enemyStats`, but it changes the feel (fewer, tankier enemies), so it needs the bench to confirm the run length holds.

## 3.6 Heroes

Today the hero is one fixed stat block (`PLAYER` in `config.ts`) and one model (the KayKit Rogue). Power pads multiply both weapons by 1.4 per level, so the hero scales but never changes shape.

Proposal: three starting loadouts, chosen on the title screen, not switchable mid run. That keeps the run economy intact and adds a reason to replay.

| Hero | Sword | Bow | Speed | Magnet | Extra | Fantasy |
|---|---|---|---|---|---|---|
| Rogue (current) | 2.0 dmg, 1.5 range, 0.35 cd | 1.0 dmg, 5.0 range, 0.55 cd | 4.4 | 1.8 | none | the baseline |
| Ranger | 1.2 dmg | 1.6 dmg, 6.5 range, 0.45 cd | 4.6 | 2.2 | +1 pierce on every bolt (the `piercingBolt` mod at level 1) | weak in melee, kills at range |
| Warden | 3.2 dmg, 1.7 range, 0.5 cd | 0.6 dmg | 4.0 | 1.8 | every slash cleaves (the `whirlwind` mod at level 1) | holds the wall, ignores flyers |

Implementation: a `HeroDef` resource (four numbers plus a scene), `createGame` takes it, `updatePlayer` reads `state.hero` instead of the `PLAYER` constants, and `kit.ts`'s knight assembly becomes one scene per hero. The KayKit pack the repo ships contains only the Rogue, so two more character models have to come from the same CC0 family to keep the style.

Cost: 2 to 3 days per hero after the first (the first one includes the resource plumbing). Balance: each hero shifts the kill distribution, and the current distribution is lopsided (archers 55 to 78% of kills, cannons 0 to 19%), so the Ranger and the Warden are also a way to make the hero matter past wave 7, which `CLAUDE.md` lists as a known problem ("the knight matters little from wave 7 on"). Run the bench per hero: a Ranger that kills 40% of the wave changes the whole economy.

## 3.7 Enemies

Four kinds plus a boss, all of which walk at the castle. The missing verbs are: attack your buildings, resist a damage type, and come back from the dead.

**Sapper (from wave 9).** Walks to the nearest tower instead of the castle, and damages the building. Needs `Enemy.target_kind` and a `building.hp`, and tower destruction has to remove the upgrade pad and refund nothing. This is the biggest change of the five because it touches `updateEnemies`, `addUpgradePad`, the tower sync and the log. Cost 4 days. Balance: it punishes the documented "archers get maxed early" pattern, and it makes the outer ring pads (which are far from the castle) a liability. Expect median run length to drop 2 to 4 waves; compensate by capping sappers at 8% of a wave.

**Shieldbearer (from wave 7).** Flat damage reduction of 2 per hit, ignored by splash and pierce. One field on `Enemy`, one line in `cardDamage`. Cost 1 day. Balance: a direct answer to the archer monoculture, since many small hits are exactly what it punishes. Cannons, splash, boiling oil and the Warden's cleave become the counter. This is the best value per day in the whole list.

**Necromancer (from wave 12, one per wave).** Every 6 s it raises the last enemy that died within 3 tiles as a half health minion. Reuses `spawnEnemy` with an explicit position, and the corpse position can come from the `enemyDied` event that already exists. Cost 2 days. Balance: it fights the clear heal, because a wave that keeps re-raising never triggers the "spawnLeft 0 and no enemies" condition that heals the castle. Cap it at 3 raises, or the wave can loop forever.

**Burrower (from wave 10).** Ignores scenery and towers and surfaces inside the pad ring. Reuses the `fly` flag (which already skips `avoidSolids`) with a `submerged` timer and no attack until it surfaces. Cost 1 day. Balance: it breaks the "stand behind the wall" habit and gives the melee hero something to do.

**Warlord (boss variant, every 3rd boss).** An aura that gives nearby enemies +25% speed and +15% damage. Invert `shamanCast`: same range and timer, different effect. Cost 1 day. Balance: a boss that makes the trash dangerous, which is the answer to "bosses are the wall" without raising boss HP again.

## 3.8 Towers

Two types, seven levels each, one head, one projectile. The kits in `FILES` already contain the pieces for more (round and square bases, three variants, crystals, ballista and cannon weapons).

**Frost tower.** No meaningful damage, an area slow: enemies inside 3.0 tiles get speed times 0.65, stacking multiplicatively with the moat card down to a floor of 0.35. Needs a `slow_t` timer per enemy, which is one float and one multiply in `updateEnemies`. Cost 3 days with the model. Balance: it is a force multiplier, so it is dangerous. Keep its damage at 0.2 and its cost high (200 and up), and check the bench: a frost ring plus archers is the obvious degenerate build.

**Banner tower.** No attack. Adjacent towers (within 2.5 tiles) get +12% damage and +8% fire rate per banner level, max 2 levels. Reuses `towerStats` with a neighbour scan over `G.buildings` (26 buildings maximum, so it is free). Cost 2 days. Balance: it rewards the middle ring cluster and makes pad placement matter, which is the one strategic decision the current layout does not reward.

**Mortar.** Cannon mechanics with range 7.0, minimum range 2.5, splash 2.0, cooldown 3.2 s, ground only. Two entries in `TOWER_STATS` plus a minimum range check in `updateBuildings`. Cost 1 day. Balance: the answer to a clumped wave at range, useless alone. It also gives the outer ring a purpose, since long range from the rim covers the whole clearing.

**Trap pad.** A one-shot mine bought for coins, placed on the ground, that detonates for splash 1.6 and 8 damage when an enemy walks over it. Reuses `Drop` physics for placement and the `Shot` splash resolution for the blast. Cost 2 days. Balance: a coin sink that does not add to the multiplicative damage pile, which is exactly what this economy needs.

## 3.9 Tools (consumables)

The game has no inventory and no buttons in combat, which is why it works with one thumb. Three wave-scoped tools keep that: each is bought between waves with coins in hand, and each is a temporary overlay on `G.mods`, which every consumer already reads.

| Tool | Effect | Reuses | Price |
|---|---|---|---|
| Volley | every archer fires 3 arrows for the next 8 s | `mods.arrowRain` as a timed flag | 120 + 20 per wave |
| Rally | wolves and peons +50% speed and +50% capacity for 10 s | `HELPERS.dog.speed`, `capacity` as multipliers | 100 |
| Masonry | instant 25% castle heal, no expansion | the `repair` pad heal, without `castleLevel` | 80 + 10 per wave |

Cost: 3 days including a small bottom-right button row and the timers. Balance: these are coin sinks, and money is the difficulty lever the author explicitly warns about ("with more loot, towers and the forge grow faster than enemies and the game breaks"). Price them at 8 to 15% of a wave's income and re-run the bench, because a sink that is too cheap shortens runs by starving the forge, and one that is too expensive is dead content.

## 3.10 Tech tree

The current progression is 26 hand placed pads, unlocked by how many things you have built. That is a tech tree with no visible tree: the player cannot see what comes next, and the order is fixed.

Proposal: keep pads as the physical build surface and add a research overlay between waves, three branches, four tiers each.

| Branch | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| Fortification | +10 castle max HP | clear heal +3% | towers +10% range | castle regenerates 1% per wave |
| Industry | forge cost multiplier 1.5 to 1.35 | peon capacity +25% | wolf bite +40% | tables hold 25% more |
| Warfare | archer +10% damage | cannon +15% splash | +1 pierce on hero bolts | all damage +8% |

Mechanically it writes into the same `G.mods` struct that cards already fill, with a `tech_` prefix, so `cardDamage`, `towerStats`, `spawnEnemy`, `waveEndBonuses` and `shamanCast` all pick it up with no changes. Pad `unlock` becomes `unlock_by_research` for the outer ring, which turns eight invisible pads into eight visible goals.

Cost: 6 to 8 days including the overlay, the branch data and the art. Balance risk: it is a fourth multiplier on top of tower levels, forge, Power and cards. `CLAUDE.md` documents that this pile is where the game breaks, so the mitigation has to be structural, not a tuning pass: cap the total `allDmg` multiplier, or make tech additive with cards instead of multiplicative, and require a bench run per tier. If that discipline is not acceptable, ship the tech tree as a *replacement* for the card system's stacking, not an addition.

A cheaper first step that gets most of the value: make the tech tree visual only. Draw the existing pad list as a tree in the HUD (what is built, what unlocked, what it costs). Cost 1 day, zero balance risk, and it fixes the "player cannot see what comes next" problem that the unlock-by-build-count rule creates.

## 3.11 Cost and risk summary

| Item | Days | Balance risk | Mobile value |
|---|---|---|---|
| Tap to build, magnet, fixed stick base, safe area | 4 | none | high |
| Card sheet with auto pick | 2 | none | high |
| Raid mode (5 waves) | 2 | none, same curves | high |
| Save and resume | 3 | none | high |
| Daily seeded run | 2 | none | medium |
| Shieldbearer enemy | 1 | low, counterable | medium |
| Burrower enemy | 1 | low | medium |
| Warlord boss variant | 1 | low | medium |
| Necromancer enemy | 2 | medium, interacts with clear heal | medium |
| Sapper enemy (targets towers) | 4 | medium, touches building state | medium |
| Mortar tower | 1 | low | medium |
| Banner tower | 2 | medium, multiplicative | medium |
| Trap pad | 2 | low, it is a sink | medium |
| Frost tower | 3 | high, degenerate build risk | medium |
| Three tools | 3 | medium, money sink | high |
| Heroes (three) | 6 to 9 | medium, changes kill distribution | high |
| Tech tree | 6 to 8 | high, fourth multiplier | medium |
| Pad tree HUD (visual only) | 1 | none | high |

## 3.12 What to cut

- **The outer ring pads.** Eight of the 26 pads cost 850 to 2,600 and unlock at 13 to 20 builds. Real players have a documented median of 15 to 20 waves, and cannons already get 0 to 19% of kills, so most of that content is never seen. Replacing it with a research gate (3.10) or deleting it is a content decision, but leaving it as invisible late pads is wasted work.
- **Castle levels 4 and 5.** Repair gets 0 to 5% of spending on Nightmare according to the notes, and the model work for levels 4 and 5 (banners, high window roofs, crystal) is significant. Three levels is enough if repair stays a panic button.
- **The `poc/` folder.** Historical, 678 lines, superseded. It costs nothing to keep but it is noise in a repo that is otherwise tidy.
- **Card preview tooling in the shipping build.** It is already dev only. Keep it that way.

## 3.13 A suggested first sprint

Two weeks, aimed at the two things that decide whether the port happens at all:

1. P0 spike (3 days): camera, import scale, one skeleton, one tower, touch to world direction. Screenshot comparison against the JS build at 375x812 and 1280x720.
2. P1 simulation port for the three update functions that carry the economy (`updateWaves`, `updatePlayer` payment, `updateEnemies` movement) plus the bench (4 days). Run the bench against the documented medians.
3. Seeded RNG and the `enemyStats` split (2 days), because everything after it depends on reproducible runs.
4. Tap to build and the magnet change as a design test in the current JS build (1 day), so the mobile feel is validated before the port commits to it.
5. Go or no-go review (1 day): bench within 2 waves of the documented medians, camera match confirmed, frame budget measured on a real mid range phone.

If step 2 cannot get within two waves, stop and fix the maths before building any UI. A port that looks right and plays wrong is the expensive failure mode.

## 3.14 Open questions for the author

1. Does the port need the web build at all, or is Android enough? If web is dropped, C# becomes viable and the simulation can be a near copy of the TypeScript, which changes the cost of P1 by several days.
2. Does the Spanish UI stay first, or does the port flip to English first with Spanish as a translation? The 128 keys are already both, so this is a presentation order question.
3. Does the Supabase project move with the port, or does the new build get its own project? Moving it keeps the score history and the telemetry, which is the data the balance work depends on.
4. Is the endless run the product, or is the phone session the product? That answer decides whether Raid mode and save are P5 or P2.
5. Target device floor. A 2019 mid range Android phone and a 2023 one are a factor of two in GPU budget, and it decides whether shadows ship on mobile.
6. Does the art stay Kenney/KayKit CC0, or does the port commission art? Everything in the plan assumes the existing 8.12 MB of CC0 models, and heroes or new towers need more of the same family to stay coherent.

---

# Appendix: numbers used in this document

Code: 23 TypeScript files, 6,244 lines in `src/`. Largest files: `sim.ts` 997, `view.ts` 867, `main.ts` 447, `dev/panel.ts` 434, `audio.ts` 392, `i18n.ts` 352, `kit.ts` 350, `music.ts` 317, `assets.ts` 308, `config.ts` 247, `types.ts` 222, `cheats.ts` 212.

Content: 28 cards, 26 pads, 4 enemy kinds plus boss, 2 tower types times 7 levels, 5 castle levels, 5 hut and kennel levels, 128 translation keys, 20 sound effects, 11 sample groups of 5 variants on disk (9 of them loaded).

Assets: 155 files under `public/models/`, 8,319 KB in total, of which 139 are `.glb` or `.gltf`: kaykit 1,936 KB, animals 1,876 KB, td 1,220 KB, skeletons 1,093 KB, castle 994 KB, monsters 503 KB, nature 247 KB, chars 243 KB, town 207 KB. Audio: 55 MP3 files, 0.24 MB.

Key constants: `BASE_HP` 60, `WORLD.playRadius` 17, `WORLD.spawnRadius` 19.5, `CASTLE_HALF` 1.46, `PLAYER` speed 4.4, `WAVES.firstDelay` 5, `interval` 40, `breakTime` 8, `bossEvery` 5, `bossHp` 6, `spawnWindow` 13, `FORGE_MULT` 1.25, `REPEAT_COST_MULT` 1.7, `TOWER_UPGRADE` maxLevel 7 / dmgMult 1.35 / rangeAdd 0.3 / cdMult 0.92, `CARD_RULES` hand 3 / rerollBase 5 / rerollMult 1.5, `RARITY_WEIGHT` 55/35/10.

Engine: Godot 4.7.2 stable, released 18 August 2026, built from commit `ed1daf0bf`, 57 fixes over 4.7.1, no known incompatibilities with 4.7.1.
