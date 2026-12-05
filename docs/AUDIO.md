# Audio latency (T7.4)

The number that matters is the delay between a tap and the sound it makes: the driver's or the
browser's buffer (`AudioServer.get_output_latency()`) plus the wait for the next mix
(`AudioServer.get_time_to_next_mix()`). `services/audio_latency.gd` measures both, and the
probe reports them together with the browser's own `AudioContext` figures on the web.

Two ways to run it:

```
godot --headless --path . --script tools/latency_probe.gd    # desktop and mobile builds
<web build url>?latency=1                                     # browser; result in the page title
```

The web route exists because a web export cannot take `--script`: with `?latency=1` on the
URL, `Sfx` runs the same measurement two frames in and writes it to the console and to
`document.title`, so a device run is read from the title bar without a debugger attached.

## The file count and the cost, settled

- **The port plan's 65 files are superseded by the manifest.** Port plan 2.8 counts "20 effects
  plus the five sample variants of the nine groups" as 65 files. `docs/ASSETS.md` section 12
  lists 49 sound rows and its section 15 counts 49, and `agents.md` section 8 makes a file that
  is not in the manifest a review blocker. The manifest is the contract: 49 sound files ship,
  and the prototype's five-variant sample behaviour is reproduced as per-play pitch and gain
  variation in `Sfx` instead of as 40 duplicate files. The port plan's number is history.
- **4.76 MB is the accepted cost of the stated lengths.** 49 sound effects: 2.06 MB (24.43 s,
  mono 44.1 kHz 16 bit, the lengths in ASSETS.md 12.1 and nothing else). Three music loops:
  2.70 MB (144 s, Ogg Vorbis quality 5, stereo). Total 4.76 MB. The "audio under 2 MB" line in
  ASSETS.md section 2 was written before the per-row lengths in 12.1 were fixed: those lengths
  in that format are 2.06 MB before any music, so the line cannot be met and is not a target.
  Nothing is cut to chase it: the boss track stays and the music stays at quality 5.

## What was measured, and where

| Build | Date | Buffer | To next mix | Total | Verdict |
|---|---|---|---|---|---|
| Desktop, this CI container | 2026-12-05 | 0.0 ms | 75 to 86 ms | 75 to 86 ms | **not a device number**: the container has no sound device, so Godot falls back to its `Dummy` driver, which reports no output latency and mixes on its own timer. Useful only to prove the probe runs. |
| Web, Chrome, this container | 2026-12-05 | not measured | not measured | not measured | The web build exports and serves, but two headless Chrome runs (SwiftShader, autoplay allowed, 20 s and 55 s budgets) never returned a page title, so no browser figure is recorded. |
| Web, iOS Safari | not measured | not measured | not measured | not measured | No iOS device in this environment. This is the row the check exists for. |

So T7.4 is **partial**: the probe ships, the export builds, and the two numbers a device run
needs are one URL away, but the iOS Safari figure this task asks for has not been taken.

## What the engine says it will be on the web

- `audio/driver/output_latency.web` defaults to **50 ms**, which is the buffer the web audio
  driver asks the browser for. The probe prints it as `driver_latency_web_setting_ms`.
- The 4.7 web export ships an AudioWorklet (`index.audio.worklet.js` in the export), so the
  mixer runs off the main thread even in a single threaded build. That is what keeps a 60 fps
  frame from stretching the audio path; it does not remove the browser's own buffer.
- iOS Safari starts an `AudioContext` suspended until a user gesture. Godot resumes it on the
  first pointer event, so the first tap of a session can land before the context is running.

## The workaround, and its cost

**Accepted:** the game starts its music and effects on the first gesture, and the mixer runs
on the AudioWorklet, which is the shape Godot's web export gives us. Nothing in the game waits
on a latency figure, and the per-sound minimum gap (T7.2) is what keeps a burst of deaths from
turning into a smear regardless of the buffer.

**Known cost, listed rather than hidden:** on iOS Safari the first sound of a session can be
late by the context resume plus the browser buffer, and the steady state carries the 50 ms web
buffer on top of the device's own output latency. The workaround that would remove it
(pre-rendering every sound into one long AudioBuffer and scheduling from it, or moving the
whole audio path to the AudioWorklet with a shorter buffer) is a rewrite of the playback layer
for one platform, and it is not taken here.

## What a device run has to do

1. Deploy the web build (T16.1) and open it on the iPhone with `?latency=1` appended.
2. Read the page title: `out=<ms> next=<ms> total=<ms> base=<ms> browser_out=<ms> rate=<hz>`.
3. Fill the iOS Safari row above. If `total` is over about 100 ms, the first-tap workaround
   moves from "known cost" to "work item", and the row is the evidence for it.

# The lobby bed's loop point

The front end opens on a music bed rather than on a song, and a bed is the one place a loop
point is heard: a phrase that ends, a kit hit on the first beat of bar 0, or a reverb tail that
stops dead all say "the music just started again" to a player who is reading a menu.

`music_menu.ogg` is therefore rendered differently from the two in-run loops, by
`tools/audio/render_music.py`:

- **No kit.** The drum and the shaker are out, so no bar line is marked by a hit.
- **The pad and the bass are held across the bar line** (`BAR * 1.05`), and the harp sits under
  them. The layer that does not restart when the bar does is the one that carries the seam.
- **The loop is rendered as a circle.** The piece is played twice into one buffer and the second
  pass ships, so the first bar starts on the first pass's reverb and the last bar ends at the
  level every other bar ends at. Folding the tail on top as well (the obvious first attempt)
  doubles the reverb at the head and produces exactly the bump this is meant to remove; it was
  measured at 2.9x on the low band against 1.0x for a normal bar line, and it is not in the
  renderer.

## What it measures

Ten-millisecond RMS either side of every bar line, 18 bars at 90 BPM, read off the decoded
Ogg. A loop point that reads as a seam is a ratio outside the file's own bar lines; a loop
point that reads as music is one more bar line.

| File | Bar lines, full band | Loop point, full band | Bar lines, under 400 Hz | Loop point, under 400 Hz |
|---|---|---|---|---|
| `music_menu.ogg`, before | 8.74 to 16.29 | 10.75 | 12.27 to 20.35 | 12.49 |
| `music_menu.ogg`, after | 2.02 to 3.82 | 4.07 | 0.47 to 1.50 | 1.91 |
| `music_menu.ogg`, after, as rendered (PCM) | 2.02 to 3.82 | 2.53 | 0.58 to 1.52 | 1.18 |

The "before" file is the intro-less variant of the run piece with the kit in, and every bar
line in it was a 9 to 20x step, which is what a drum does. In the rendered bed the loop point
sits inside the bar-line range in both bands, so it is one more bar line. The decoded Ogg adds
the one thing the renderer cannot fix: libvorbis ramps the last ~20 ms of a stream, which lifts
the measured loop step from 2.53 to 4.07 and from 1.18 to 1.91. That ramp is the last 20 ms of
a 48 s file, at about -45 dBFS.

Peak 0.082 and 0.0185 RMS, against 0.143 and 0.0244 for the old menu track: about 2.4 dB
quieter, which is what "a bed under the UI" means.

`music_run.ogg` and `music_boss.ogg` are re-rendered by the same code, so the tool still
reproduces every file it ships. They keep their kit, so their bar lines stay accented; their
seams gain the same circular treatment.
