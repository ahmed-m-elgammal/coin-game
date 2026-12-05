# Performance

What the M0 spike costs, what that says about the frame budget on a mid-range phone, what was
fixed, and what is deliberately still open. Every number here came out of
`tools/perf_probe.gd` on the machine described in section 2. Where a number is an estimate the
line says so and gives the method.

## 1. What this covers

The repository today is an E0 scaffold and the E1 spike: an orthographic camera rig, one GLB
character, a drag-anywhere stick, and a harness scene (`scenes/main.tscn`, `render/spike.gd`)
that moves one unit. There is no simulation, no world, no HUD and no audio. So this is not a
report on a game's frame time. It is three things that are true now and stay true:

1. What the spike itself does every frame, measured rather than asserted.
2. What the renderer will cost per entity once the world arrives, measured on the real hero
   model and on 90 of them on screen at once.
3. The per entity costs that E5 inherits, so a wave is designed against numbers instead of
   against a hope.

Anything that needs the world, the HUD, the audio mixer or a real phone is in section 6 with
the decision it is waiting on.

## 2. How the numbers were taken

- Godot 4.7.2.stable.official.ed1daf0bf, the version the project pins.
- A single vCPU Linux container, 1 GB of RAM. No GPU. Rendering goes through Mesa 23.2
  llvmpipe (OpenGL 4.5, Compatibility backend), a CPU rasteriser, under Xvfb.
- `tools/perf_probe.gd`, three modes, all in this document's tables:

```
godot --headless --script tools/perf_probe.gd                       # CPU, per call costs
godot --headless --script tools/perf_probe.gd -- --loop --units 89 --frames 200
xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 \
    --script tools/perf_probe.gd -- --render --units 89 --frames 20 --shot /tmp/x.png
```

What carries over from this box to a phone and what does not:

- Draw calls, render objects and primitives are issued by the engine, not by the rasteriser.
  These counts are what a phone would issue for the same scene. They are the numbers to trust.
- Per frame CPU time in headless mode is real GDScript and engine work: node processing,
  animation, transform propagation. The absolute number is inflated by this box being slow and
  single core; the per entity delta is the useful part.
- Frame time under llvmpipe is a CPU rasteriser number. It is used here only to compare two
  configurations of the same scene, never as a prediction of phone frame time.
- Anything about thermals, fill rate at phone resolutions, or driver behaviour needs the device
  floor in D10. It is not measured here.
- Each figure was run three times and the spread is under 5 percent, with one exception: the
  first run after a fresh import has a cold page cache, which inflated the one character figure
  from 30 us to 158 us and the 90 character build from 8.5 ms to 12.3 ms. Run the probe once to
  warm it, then take the second run.

## 3. The frame budget

`docs/ARCHITECTURE.md` section 12 sets the target: 16.6 ms at 60 fps on a mid-range Android
phone, 120 to 600 draw calls, 60 to 90 animated enemies on screen, a 1024 shadow atlas with one
split, and a simulation step under 2 ms at wave 20.

Filling that 16.6 ms with what has actually been measured, and leaving the rest open:

| Slice | Measured or budgeted | Source |
|---|---|---|
| 90 animated characters, CPU (node processing + animation) | 1.1 ms | measured, 12.3 us per character |
| Scene, camera rig, HUD, one unit, CPU | 1.1 ms | measured on this box, so an upper bound |
| Simulation step at wave 20 | 2.0 ms | budget, ARCHITECTURE 12, not measurable until E2 |
| The Necromancer's skeletons, 10 alive (D3) | 10 more animated units, 10 draw calls after the bake, and two scans of them per step: the helper pass (10 x the wave's enemies distance checks, about 600 at 60 enemies) and the enemy side, which swings at a helper that fights (60 enemies x 10 helpers, another 600) | budget: the cap is `HeroDef.signature` params, 6 at level 1, 8 at level 4, 10 at level 7, so both scans are O(cap x enemies); the enemy scan is one distance per helper per enemy, it allocates nothing, and a helper that falls is compacted out of the array in place |
| Audio, 14 pooled voices | not measured | E7 |
| Rendering, 90 enemies | 1,260 draw calls today, 180 after the bake in 6.1 | measured |
| Everything else (render, fill, driver) | the remainder | needs the device floor |

The two CPU rows and the simulation budget come to about 4.2 ms of a 16.6 ms frame, which
leaves roughly 12 ms for the GPU side on a phone. That is comfortable, and it stays comfortable
only if the per entity costs below do not grow.

## 4. Baseline: what the spike did on main at 9668ca3

Rendered, `--frames 20`, one unit (the scene's own):

| | 1280x720 | 375x812 |
|---|---|---|
| Draw calls | 32 | 32 |
| Render objects | 204 | 202 |
| Primitives | 8,536 | 8,026 |
| Video memory | 20.2 MB | 15.5 MB |
| Frame time, llvmpipe | 147.1 ms | 71.9 ms |

With 89 extra characters, 90 on screen:

| | 1280x720 | 375x812 |
|---|---|---|
| Draw calls | 1,278 | 1,264 |
| Render objects | 1,450 | 1,434 |
| Primitives | 444,992 | 395,050 |
| Video memory | 35.8 MB | 31.1 MB |
| Frame time, llvmpipe | 385.0 ms | 277.7 ms |

The hero model is seven mesh parts on one material, so each character is 14 draw calls: seven
in the colour pass and seven in the shadow pass. 90 characters is 1,260 draw calls on its own,
twice the ceiling in ARCHITECTURE 12, before a single tower, coin, tree or label.

CPU, headless, frame cap 60, 200 frames, user plus system time divided by frames:

| Scene | CPU per frame |
|---|---|
| Spike as shipped | 1.14 ms |
| Spike plus 89 characters | 2.23 ms |
| Per animated character | 12.3 us |

Per call cost of the per frame functions, 2,000 calls each, headless:

| Function | Per call |
|---|---|
| `spike._process` with the debug readout | 5.25 us |
| `spike._process` with `show_debug` off | 0.30 us |
| `spike._physics_process` while walking | 2.48 us |
| `CameraRig._process` | 0.63 us |

Bringing characters on screen:

| | Before |
|---|---|
| `character.tscn` instantiate | 69 us |
| `_ready`, which is the scale and the clip library | 838 us |
| 90 characters built | 84.1 ms, +8.85 MB static memory, 1,171 nodes |
| 90 characters freed | 5.8 ms |

838 us of `_ready` against 69 us of instantiate is the clip library: `UnitView._build_clips`
instantiated both animation GLB scenes and duplicated four Animation resources for every unit.
Both animation libraries also carry six skinned meshes each (6,916 triangles), so that work
built and threw away a full character twice per unit.

## 5. What changed, and what each one was worth

### 5.1 One clip library per unit kind, not per unit

`render/units.gd` builds the AnimationLibrary once per clip source set and shares it. Each
unit's AnimationPlayer still owns its playhead and its own `root_node`, which is what makes
sharing correct; `tests/test_unit_view.gd` asserts exactly that (one library object, two
advancing clocks, a skeleton pose that changes, a clip switch that does not restart).

| | Before | After |
|---|---|---|
| `_ready` per character | 838 us | 29.6 us |
| 90 characters built | 84.1 ms | 8.3 ms |
| Static memory, 90 characters | +8.85 MB | +5.03 MB |
| Nodes per character | 14 | 14 |

A wave of 90 now costs 8 ms of hitch instead of 84 ms, and 3.8 MB less static memory. The
remaining 5 MB is 56 KB per character of skeleton and skinning data, which is the floor for a
pooled skinned scene and is what `Perf.max_pooled_enemies` has to be sized against.

### 5.2 The debug readout runs at 10 Hz

`render/spike.gd` rebuilt a formatted string and set `Label.text` every frame. That is 4.95 us
of script time per frame for a debug overlay, and a text reshape and canvas redraw on top of it.

| | Before | After |
|---|---|---|
| `spike._process` per call | 5.25 us | 1.07 us |
| Work done per second at 60 fps | 60 rebuilds | 10 rebuilds |

The render side of it is visible too: at 1280x720 with 90 characters, hiding the readout and the
grid took the software frame from 385.0 ms to 377.8 ms. Small in a CPU rasteriser and not a
phone number, but it is the same class of waste that T5.5 exists to prevent at 200 labels.

### 5.3 Shadow pass trimmed, frame rate capped

`project.godot` now sets `rendering/lights_and_shadows/directional_shadow/size=1024` and
`application/run/max_fps=60`; the four ground meshes in `scenes/main.tscn` no longer cast
shadows. The atlas was at the engine default of 4096, sixteen times the budget in
ARCHITECTURE 12 and 67 MB of shadow map per frame if it is ever fully used.

| 1280x720, spike only | Draw calls | Primitives | Frame time, llvmpipe |
|---|---|---|---|
| Atlas 4096, ground casting | 32 | 8,536 | 138.6 to 147.1 ms |
| Atlas 1024, ground casting | 32 | 8,536 | 117.3 ms |
| Atlas 1024, ground not casting | 28 | 7,190 | 116.4 ms |

| 375x812, spike only | Draw calls | Frame time |
|---|---|---|
| Before | 32 | 71.9 ms |
| After | 28 | 46.7 ms |

Run to run spread on this box is about 5 percent, so read the atlas change as 15 to 20 percent
of a software rasterised frame and the ground change as 4 draw calls and 1,346 primitives, not
as a millisecond figure. On a phone the atlas change is the interesting one: a 4096 shadow map
is 16 times the shadow fill per frame, and shadow fill is bandwidth.

Video memory did not move (20.2 MB before and after), so this is a fill and bandwidth saving,
not a memory saving, on this renderer.

The frame cap is a battery number, not a frame time number. Measured as CPU seconds per wall
second with 90 characters, headless: uncapped 0.257 of a core, capped at 60 0.124. Same work
per frame, half the frames, half the power.

### 5.4 The world scene, measured (E5)

The first numbers from a real run drawn by `scenes/world.tscn`, taken with
`tools/perf_probe.gd --scene res://scenes/world.tscn`. The art gate is still open: every model
is a primitive stand-in from `render/stand_ins.gd`, so these are the system's draw calls, not the
finished game's. Wave 3, seed 2026, the bench autopilot at the stick.

| Frame | Draw calls | Enemies on screen / culled | Forest sectors in view |
|---|---|---|---|
| 1280x720, 91 enemies on a ring inside the view | 343 | 82 / 4 | 11 of 12 |
| 1280x720, the same ring widened 2.5x (a wave marching in) | 268 | 62 / 30 | 11 of 12 |
| 1280x720, widened ring, cull off | 294 | 92 / 0 | 11 of 12 |
| 375x812, 91 enemies on a ring inside the view | 309 | 72 / 14 | 7 of 12 |
| 1280x720, wave 9 board, field empty (4 towers, 1 enemy left) | 201 | 3 / 7 | 10 of 12 |

So the board costs about 200 draw calls with the field empty, 30 of them the forest, and a 90
character wave adds 140. Both sit inside the prototype's 120 to 600 band that T5.6 is judged
against, at the top of the band rather than the bottom.

The on screen cull, as measured rather than as intended: `EnemyPool.sync` costs 374 us per frame
with the cull and 310 us without it at 91 enemies. It does not pay for itself yet, and the
reason is the art gate: what it skips today is a sine bob, which is nearly free, while the test
costs 6 to 12 plane checks per enemy in GDScript. What it buys now is draw calls (294 to 268 in
the widened frame); what it will buy after the art drop is the skinned pose work, which is the
expensive half of a character. The planes are fetched once per `sync` instead of through
`Camera3D.is_position_in_frustum`, which rebuilds all six per call, and `tests/test_world.gd`
asserts the pooled test agrees with the engine's on every enemy.

Frame time from these runs is llvmpipe, a CPU rasteriser: 170 to 290 ms per frame. It is not a
phone number and is not quoted as one. D10 is unanswered, so T5.6's 16.6 ms is unjudged here.

### 5.5 The real art, measured (feat/real-art)

The stand-ins are gone and the world draws the CC0 kits' own geometry (`docs/ASSETS.md` 3.4).
Same probe, same box, same flags as 5.4, so the two tables are comparable:

```
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
    --resolution 1280x720 --script tools/perf_probe.gd -- \
    --render --scene res://scenes/world.tscn --wave 3 --enemies 90 --frames 30
```

| 91 enemies, wave 3 | Draw calls | Primitives | Video memory |
|---|---|---|---|
| 1280x720, cull on | 548 | 1,190,234 | 54.6 MB |
| 1280x720, cull off | 552 | 1,204,016 | 54.6 MB |
| 375x812, cull on | 498 | 1,054,486 | 49.9 MB |
| 1280x720, ring widened 2.5x, cull on | 386 | 738,636 | 54.7 MB |

Against the stand-in build in 5.4, which was 343 draw calls for the same wave, the real art
costs about 205 more and 2.7 times the primitives. It is inside the 120 to 600 band, at the top
of it rather than in the middle, and the frame time in this table is an llvmpipe number, not a
phone number: the device floor is still D10.

**The headroom, in the terms the band is written in.** 548 of 600 leaves 52 draw calls, which is
about 8 percent, and that is the number a bigger wave or a busier board eats first. Nothing in
this build is over the band; the wave that was measured is 91 enemies, above the 60 to 90 the
frame budget in section 3 assumes. If D10 turns out to be a 2019 phone, the levers go in this
order, cheapest first:

1. Enemy shadows off. Every enemy is drawn once for colour and once for the shadow map, so this
   removes one draw call per surface: about 180 at 91 enemies, and 5 per bat, since the bat kept
   five surfaces. It is the largest single lever and it is one setting per pool, not a geometry
   change.
2. The glow-eyes material. A skeleton enemy is two surfaces because its eyes are a second
   material with no texture; folding them into the character atlas takes each skeleton from 4
   draw calls (two surfaces, colour and shadow) to 2, about 90 at this wave.
3. Scenery. One MultiMesh per species per sector is 30 nodes on this board; bucketing a sector
   to two species instead of three takes roughly a third of them away.

Geometry is not on that list on purpose: the primitives were cheaper and wrong.

Where the draw calls go, per entity, measured by baking one of each and reading the surface
count:

| Entity | Before the merge | After | Why |
|---|---|---|---|
| Skeleton enemy (warrior, minion, mage) | 10 mesh parts, 20 draw calls with shadows | 2 surfaces, 4 draw calls | one surface per material; the glow eyes are the second |
| Bat | 101 primitives, 202 draw calls | 5 surfaces, 10 draw calls | its six flat materials, one surface each |
| Tower level | 8 to 12 kit pieces | 1 surface | `tools/merge_static.gd`, one bake per level |
| Castle, hut, kennel | 20 to 40 pieces | 1 to 2 surfaces | same bake, per material |

The character merge is `render/merge_skinned.gd`: it concatenates the parts' skinned arrays,
which is safe because every part of one character comes from one glTF file and shares one rig,
and it folds a weapon (or the bat's eyes) into the mesh weighted to the bone it rides, so a
sword is not a draw call per enemy. That is 6.1's bake, done. The 90 character frame in section
4's table, 1,260 draw calls for enemies alone, is now 360 for the same 90.

### 5.6 The hit flash's draw calls (feat/ui-feel)

A hit flashes the enemy white for `Balance.enemy_hit_flash` seconds (0.12). The flash is a
`material_overlay` from a set of four shared materials, one per alpha step, so there is no per
enemy material clone (port plan 2.5, trap 5), and it re-renders each lit mesh while it is lit:
one extra draw call per surface, colour and shadow, for up to 0.12 s after each hit.

Not separately measured; the method is the count. The worst realistic case is the busiest
0.12 s of a wave: the wave 3 frame in 5.5 has two towers and the hero striking, which lights a
handful of enemies at once. At two surfaces per skeleton that is 4 extra calls per lit enemy,
so a dozen simultaneous flashes add about 50 against the 52 of headroom the 5.5 frame has.
That is the whole band's margin in the worst 0.12 s of a wave, so if D10 lands on a 2019 phone
the flash joins the lever list above: quantize harder (fewer steps), skip the overlay in the
shadow pass, or flash only the nearest N lit enemies. On anything newer it is noise: the same
12 enemies without the flash are already 48 draw calls.

## 6. Deliberately deferred, with the decision each one needs

### 6.1 Merge each character's seven mesh parts into one. Landed with the art drop.

The hero is seven mesh parts on one material with one skeleton, so a bake that merges them
gives one surface: 2 draw calls per character instead of 14. Measured by hiding six of the
seven parts on each of 89 spawned characters, which is what the merged mesh would cost:

| 90 characters, 1280x720 | Draw calls | Primitives | Frame time, llvmpipe |
|---|---|---|---|
| Today, seven parts | 1,274 | 443,646 | 354.0 ms |
| One part per character | 206 | 50,978 | 147.0 ms |

That is 6.2 times fewer draw calls and 2.4 times less frame time in a CPU rasteriser. The
primitive count is not comparable, because hiding parts hides triangles.

The work is a `merge_static.gd`-style bake for skinned meshes, which is T5.3's tooling and
T5.4's pooling, and it needs a provenance row in `docs/ASSETS.md` section 3.2 like every other
baked asset. It is not done here because a half built bake in the render path is worse than a
measured number and a named task.

**Update (feat/real-art):** this is built and measured, see 5.5. One enemy is 2 surfaces
after `render/merge_skinned.gd`, 5 for the bat, and the numbers above are what the art drop
actually landed at. What is still open is the device floor, D10: at 548 draw calls for a wave
of 91, a 2019 phone is the configuration where the next lever matters.

What it needs from Ahmed: the device floor, D10. Under option A, a 2019 mid-range Android, 1,260
draw calls for enemies alone is over the ceiling before anything else is drawn, so the bake is
mandatory before M2 and should move into T5.3's scope now. Under option B there is room to ship
without it and treat it as a T5.6 optimisation.

### 6.2 Render resolution. Needs a decision on look against battery.

`display/window/stretch/mode` is `disabled`, so on a 1080x2400 phone the 3D viewport is the full
2.6 megapixels. The spike's fill cost scales with pixels: 0.30 megapixels at 375x812 took 46.7 ms
in llvmpipe against 116.4 ms at 0.92 megapixels, about 1.9 times the time for 3.0 times the
pixels, so the fixed per frame cost is significant and the fill part is real. Rendering at a
720p class viewport and upscaling with `stretch/mode=canvas_items` is the single biggest lever a
phone game has, and it is a visual decision (a slightly softer image for a much cheaper frame),
not an engineering one. T6.4 owns the layout pass and should settle it, with the battery saver
profile in T7.3 as the fallback for the low end.

`display/window/handheld/orientation` is also still the engine default of landscape while the
port plan locks portrait. That is T6.4's, noted here only because it changes the viewport the
budget above is computed for.

### 6.3 The animation libraries ship a duplicate character each.

`anim_rig_medium_general.glb` and `anim_rig_medium_movement.glb` are 1.52 MB of the 2.0 MB
`assets/models`, and each one contains six skinned meshes (6,916 triangles) that nothing renders:
the clips are the point, the geometry is a copy of the rig. After 5.1 they are no longer
instantiated per unit, but they are still imported, still in the pck, and still 605 KB of the
823 KB the three models take in the import cache. Stripping the meshes at export and keeping only
the animation tracks is an asset pipeline change, needs a re-export of two third party files and
its own `docs/ASSETS.md` provenance line, so it is not done here. The models are inside the 9 MB
budget either way (2.0 MB of 9), which is why this is a pck size item for T16.1 and not a frame
time item.

### 6.4 Physics bodies. A rule, not a task.

The spike has no physics body at all, and an enemy costs 12.3 us per frame as a plain scene
node. A `CharacterBody3D` or an `Area3D` per enemy adds a physics server object, a shape and a
broadphase entry on top of that, and buys nothing, because collision is a simulation rule and
the simulation owns it (`docs/ARCHITECTURE.md` section 3). Keep enemies out of the physics
server. The only physics objects in a run should be the ones a human clicks, if any. If a future
task wants a body per enemy, it should bring a measurement of what the body adds, not a guess.

### 6.5 The simulation step budget is unmeasured.

ARCHITECTURE 12 says under 2 ms per step at wave 20. There is no `Sim.step` yet, so nothing here
touches it. `tools/perf_probe.gd` should grow a `--sim` mode that runs a scripted 20-wave timeline
and reports step time when E2 lands; until then the 2 ms is a target with no instrument.

### 6.6 Shadow filter quality and the battery saver profile. Needs T7.3.

`rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality` is still the engine
default of 2. The port plan asks for one split and a 1024 atlas, both now set, and nothing about
the filter. Whether the filter drops for the battery saver profile is a look decision, and it
cannot be measured without the device floor.

### 6.7 The emissive eyes. 62 draw calls to keep them glowing.

A merged character draws one surface per material, and the skeleton's eyes are a second,
emissive surface. Merging keeps them in the mesh, and the merged render shows them as ordinary
lit surfaces where the unmerged one glows. Splitting the emissive surface back out as its own
mesh costs 62 draw calls at 90 characters, 433 to 495, which is 14 percent of every draw call
bought back in this pass. It was not shipped: draw calls are the only measure that transfers to
a phone, and a glow is cosmetic. The number is here so the trade can be revisited rather than
rediscovered. The split patch exists and was measured, not estimated.

### 6.8 The bat's eyes. Keeping them on the head costs 154 draw calls.

A mesh the source scene pins to a bone, the bat's eyes and the skeleton's helmet, cannot go
through the merge in 5.5. The transform the renderer applies to a bone weighted vertex is not
recoverable from the rig: seven candidate transforms were fitted against rendered frames and the
best was still 160 px off on a 600 px frame. Baking those meshes moves the eyes off the head,
which is what the eyes did when they were baked.

Leaving them as children of their attachment node and merging only their own surfaces in place
fixes it exactly. A pixel compare of the bat against the unmerged source scene render differs in
0 of 480,000 pixels above a threshold of 8, max 1. What it costs at 90 characters, 1280x720,
wave 9, seed 2026:

| Pinned meshes | Draw calls |
|---|---|
| Baked into the character, eyes off the head | 433 |
| Left alone, own surfaces not merged | 803 |
| Left alone, own surfaces merged in place | 587 |

154 draw calls, 2 per bat. Against the band in 5.5 that is 154 of the 167 draw calls left above
433, 92 percent of the headroom for the eyes of a small enemy. Not shipped. The patch exists and
was measured.

## 7. Reproducing all of it

```
# CPU: per call costs, one character, 90 characters
godot --headless --script tools/perf_probe.gd

# CPU per frame with 90 characters, capped and uncapped
godot --headless --script tools/perf_probe.gd -- --loop --units 89 --frames 200 --max-fps 60

# draw calls and frame time, both reference viewports
xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 \
    --script tools/perf_probe.gd -- --render --units 89 --frames 20 --shot /tmp/wave.png

# the world scene: draw calls and frame time for a 90 character wave, cull on and off
xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 \
    --script tools/perf_probe.gd -- --render --scene res://scenes/world.tscn \
    --wave 3 --enemies 90 --spread 2.5 --frames 40
xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 \
    --script tools/perf_probe.gd -- --render --scene res://scenes/world.tscn \
    --wave 3 --enemies 90 --spread 2.5 --cull 0 --frames 40

# the merged mesh ceiling from 6.1
xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 \
    --script tools/perf_probe.gd -- --render --units 89 --parts 1 --frames 10
```

The probe measures and prints; it does not fail a build. It should become a CI step with a
budget assertion when the workflow in T0.2 exists and the device floor in D10 is decided, so the
draw call ceiling has something enforcing it other than a document.
