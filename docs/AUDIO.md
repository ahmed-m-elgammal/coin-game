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
