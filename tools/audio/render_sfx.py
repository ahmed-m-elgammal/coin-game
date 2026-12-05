"""Render the 49 sound effects in docs/ASSETS.md 12.1.

The prototype's own synth is the source: `audio.ts` (pablitofernandez/coinkeep) for the 25
rows marked `prototype`, `music.ts` for the music. Every row here is rendered from the same
building blocks, at the stated length, mono 44.1 kHz 16 bit.

Provenance per row, as `PROTOTYPE_CASE` below: the case in `audio.ts play()` a row is
rendered from, or "synth" for a row built from the same primitives where the prototype had no
case of its own (it had 20 `SfxName` cases for the 25 manifest rows; the UI, card, coin-drop,
build-start and hero-hurt rows are new names in the prototype's voice).

    python3 tools/audio/render_sfx.py [--out DIR]
"""

import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import dsp
from dsp import SR, Source, arp, groan, horn, noise_hit, swish, tone, war_drum, war_horn

# file (without .wav) -> (seconds, provenance). ASSETS.md 12.1, in table order.
TABLE = [
    ("ui_tap", 0.08, "synth"),
    ("ui_open", 0.25, "synth"),
    ("ui_close", 0.20, "synth"),
    ("ui_deny", 0.25, "synth"),
    ("card_offer", 0.60, "synth"),
    ("card_pick", 0.35, "synth"),
    ("coin_pickup", 0.10, "coin"),
    ("coin_drop", 0.08, "synth"),
    ("build_start", 0.40, "pay"),
    ("build_done", 0.70, "build"),
    ("upgrade", 0.55, "upgrade"),
    ("tower_fire_archer", 0.12, "arrow"),
    ("tower_fire_cannon", 0.30, "cannon"),
    ("arrow_hit", 0.10, "arrow"),
    ("cannon_blast", 0.40, "boom"),
    ("enemy_hit", 0.08, "bite"),
    ("enemy_die", 0.30, "die"),
    ("boss_spawn", 1.20, "boss"),
    ("boss_die", 1.60, "bossDie"),
    ("castle_hit", 0.35, "baseHit"),
    ("wave_start", 0.50, "wave"),
    ("wave_clear", 0.80, "waveClear"),
    ("hero_sword", 0.15, "sword"),
    ("hero_bow", 0.12, "bow"),
    ("hero_hurt", 0.20, "synth"),
    ("hero_dash", 0.30, "new"),
    ("hero_shout", 0.60, "new"),
    ("hero_volley", 0.35, "new"),
    ("falcon_cry", 0.25, "new"),
    ("tower_fire_mortar", 0.35, "new"),
    ("tower_fire_ballista", 0.30, "new"),
    ("tower_fire_arc", 0.25, "new"),
    ("tower_slow", 0.60, "new"),
    ("banner_aura", 1.00, "new"),
    ("mage_heal", 0.45, "heal"),
    ("skeleton_raise", 0.70, "new"),
    ("submerge", 0.40, "new"),
    ("hex_disable", 0.50, "new"),
    ("leech_drain", 0.50, "new"),
    ("trap_trigger", 0.35, "new"),
    ("tool_use", 0.30, "new"),
    ("freeze", 0.50, "new"),
    ("barricade_place", 0.40, "new"),
    ("keg_blast", 0.55, "new"),
    ("truce", 0.70, "new"),
    ("level_up", 0.80, "new"),
    ("chest_open", 0.90, "new"),
    ("run_win", 1.80, "new"),
    ("run_lose", 1.80, "gameOver"),
]


def bell(t, f, dur, vol, seed=0):
    """A struck bell: the fundamental plus inharmonic partials, each decaying faster."""
    out = [tone(t, "sine", f, f, dur, vol)]
    for ratio, decay, level in ((2.76, 0.45, 0.35), (5.4, 0.3, 0.2), (8.9, 0.2, 0.12)):
        out.append(tone(t, "sine", f * ratio, f * ratio, dur * decay, vol * level))
    out.append(noise_hit(t, 0.03, 2500.0, "bandpass", vol * 0.4, 2.0, seed))
    return out


def shimmer(t, notes, step, vol, dur=0.35):
    """A soft cluster of detuned sines, the spell-cast colour the prototype's heal uses."""
    out = []
    for i, f in enumerate(notes):
        out.append(tone(t + i * step, "sine", f, f * 1.004, dur, vol, 4.0))
        out.append(tone(t + i * step, "triangle", f * 2.0, f * 2.0, dur * 0.7, vol * 0.3))
    return out


def pad(t, f, dur, vol):
    """Two detuned filtered saws with a slow attack, as music.ts `pad` does it."""
    import numpy as np

    n = int(round(dur * SR))
    sig = np.zeros(n)
    for det in (-7.0, 6.0):
        sig += dsp.oscillator("sawtooth", n, f, None, "exp", det)
    sig = dsp.biquad(sig, "lowpass", 1100.0, 0.5)
    sig *= dsp.envelope(
        n,
        [(0.0, dsp.FLOOR, "set"), (dur * 0.3, vol, "exp"), (dur * 0.8, vol, "set"), (dur, dsp.FLOOR, "exp")],
    )
    return Source(t, sig)


def voices(name, seed=0):
    """The voices of one effect, at the prototype's own per-sound levels (vol = 1)."""
    v = []
    if name == "ui_tap":
        v += [tone(0.0, "square", 1200.0, 900.0, 0.03, 0.10),
              noise_hit(0.0, 0.012, 6000.0, "highpass", 0.05, 1.0, seed)]
    elif name == "ui_open":
        v += arp(0.0, [523.0, 784.0], 0.05, "triangle", 0.08)
        v += [noise_hit(0.0, 0.03, 4000.0, "highpass", 0.04, 1.0, seed)]
    elif name == "ui_close":
        v += arp(0.0, [784.0, 523.0], 0.05, "triangle", 0.08)
    elif name == "ui_deny":
        v += [tone(0.0, "square", 220.0, 180.0, 0.12, 0.10),
              tone(0.1, "square", 165.0, 140.0, 0.12, 0.10)]
    elif name == "card_offer":
        v += shimmer(0.0, [659.0, 784.0, 988.0, 1319.0], 0.09, 0.06, 0.4)
        v += [swish(0.05, 0.2, 0.05, 1.0, seed)]
    elif name == "card_pick":
        v += arp(0.0, [784.0, 1047.0, 1319.0], 0.06, "triangle", 0.1)
    elif name == "coin_pickup":
        v += [tone(0.0, "square", 1300.0, 1300.0, 0.05, 0.05),
              tone(0.04, "square", 1950.0, 1950.0, 0.06, 0.04)]
    elif name == "coin_drop":
        v += [tone(0.0, "square", 900.0, 700.0, 0.04, 0.05),
              noise_hit(0.0, 0.03, 400.0, "lowpass", 0.05, 1.0, seed)]
    elif name == "build_start":
        v += [tone(0.0, "triangle", 700.0, 900.0, 0.05, 0.08),
              noise_hit(0.1, 0.08, 1200.0, "bandpass", 0.15, 2.0, seed),
              tone(0.2, "triangle", 880.0, 1100.0, 0.06, 0.06)]
    elif name == "build_done":
        v += [noise_hit(0.0, 0.08, 1200.0, "bandpass", 0.3, 2.0, seed),
              noise_hit(0.14, 0.1, 700.0, "lowpass", 0.25, 1.0, seed + 1)]
        v += arp(0.1, [392.0, 523.0, 659.0, 784.0], 0.07, "triangle", 0.12)
        v += [tone(0.45, "triangle", 1047.0, 1047.0, 0.2, 0.08)]
    elif name == "upgrade":
        v += [noise_hit(0.0, 0.08, 1600.0, "bandpass", 0.3, 3.0, seed)]
        v += arp(0.05, [523.0, 659.0, 784.0, 1047.0], 0.06, "square", 0.05)
        v += [tone(0.4, "triangle", 1319.0, 1319.0, 0.14, 0.06)]
    elif name == "tower_fire_archer":
        v += [noise_hit(0.0, 0.06, 3200.0, "bandpass", 0.12, 3.0, seed),
              tone(0.0, "triangle", 900.0, 500.0, 0.05, 0.05)]
    elif name == "tower_fire_cannon":
        v += [tone(0.0, "sine", 120.0, 45.0, 0.25, 0.45),
              noise_hit(0.0, 0.15, 900.0, "lowpass", 0.25, 1.0, seed)]
    elif name == "arrow_hit":
        v += [noise_hit(0.0, 0.05, 2400.0, "bandpass", 0.12, 3.0, seed),
              noise_hit(0.0, 0.04, 500.0, "lowpass", 0.10, 1.0, seed + 1)]
    elif name == "cannon_blast":
        v += [noise_hit(0.0, 0.35, 600.0, "lowpass", 0.35, 1.0, seed),
              tone(0.0, "sine", 80.0, 35.0, 0.3, 0.3),
              noise_hit(0.0, 0.1, 400.0, "lowpass", 0.35, 1.0, seed + 1)]
    elif name == "enemy_hit":
        v += [noise_hit(0.0, 0.05, 1800.0, "bandpass", 0.18, 5.0, seed),
              tone(0.0, "square", 300.0, 200.0, 0.04, 0.05)]
    elif name == "enemy_die":
        v += [groan(0.0, 0.24, 0.11, 150.0, seed),
              noise_hit(0.18, 0.1, 300.0, "lowpass", 0.25, 1.0, seed + 1)]
    elif name == "boss_spawn":
        v += bell(0.0, 220.0, 0.9, 0.35, seed)
        v += bell(0.5, 220.0, 0.7, 0.3, seed + 1)
        v += horn(0.0, [110.0, 104.0, 98.0], 0.9)
        v += [tone(0.0, "sine", 55.0, 40.0, 1.1, 0.4)]
    elif name == "boss_die":
        v += [tone(0.0, "sawtooth", 300.0, 40.0, 0.8, 0.2),
              noise_hit(0.0, 0.6, 500.0, "lowpass", 0.4, 1.0, seed),
              noise_hit(0.0, 0.2, 900.0, "lowpass", 0.35, 1.0, seed + 1),
              tone(0.6, "sine", 60.0, 32.0, 0.9, 0.3),
              noise_hit(0.6, 0.7, 320.0, "lowpass", 0.22, 1.0, seed + 2)]
    elif name == "castle_hit":
        v += [tone(0.0, "sine", 90.0, 60.0, 0.2, 0.4),
              noise_hit(0.0, 0.12, 300.0, "lowpass", 0.3, 1.0, seed),
              noise_hit(0.0, 0.06, 1400.0, "bandpass", 0.12, 3.0, seed + 1)]
    elif name == "wave_start":
        v += war_drum(0.0, 0.5, seed)
        v += war_drum(0.14, 0.35, seed + 1)
        v += war_drum(0.28, 0.55, seed + 2)
        v += [war_horn(0.1, 110.0, 0.36, 0.16)]
    elif name == "wave_clear":
        v += arp(0.0, [523.0, 659.0, 784.0, 1047.0, 1319.0], 0.08, "triangle", 0.15)
        v += [tone(0.4, "triangle", 1568.0, 1568.0, 0.3, 0.07)]
    elif name == "hero_sword":
        v += [swish(0.0, 0.13, 0.22, 1.0, seed),
              noise_hit(0.06, 0.08, 500.0, "lowpass", 0.2, 1.0, seed + 1)]
    elif name == "hero_bow":
        v += [tone(0.0, "triangle", 420.0, 180.0, 0.09, 0.18),
              noise_hit(0.0, 0.05, 4000.0, "highpass", 0.08, 1.0, seed)]
    elif name == "hero_hurt":
        v += [groan(0.0, 0.15, 0.12, 190.0, seed),
              noise_hit(0.0, 0.08, 300.0, "lowpass", 0.2, 1.0, seed + 1)]
    elif name == "hero_dash":
        v += [swish(0.0, 0.18, 0.2, 0.6, seed),
              tone(0.02, "sine", 300.0, 120.0, 0.2, 0.12)]
    elif name == "hero_shout":
        v += [war_horn(0.0, 165.0, 0.5, 0.18)]
        v += [noise_hit(0.0, 0.1, 700.0, "bandpass", 0.1, 2.0, seed)]
    elif name == "hero_volley":
        for i in range(3):
            v += [noise_hit(i * 0.05, 0.06, 3200.0, "bandpass", 0.1, 3.0, seed + i)]
        v += [swish(0.0, 0.12, 0.08, 1.2, seed + 4)]
    elif name == "falcon_cry":
        v += [tone(0.0, "sine", 1800.0, 2600.0, 0.07, 0.10),
              tone(0.07, "sine", 2400.0, 1400.0, 0.12, 0.08),
              noise_hit(0.0, 0.05, 5000.0, "highpass", 0.04, 1.0, seed)]
    elif name == "tower_fire_mortar":
        v += [tone(0.0, "sine", 90.0, 40.0, 0.2, 0.4),
              noise_hit(0.0, 0.2, 500.0, "lowpass", 0.28, 1.0, seed),
              tone(0.12, "triangle", 600.0, 300.0, 0.15, 0.06)]
    elif name == "tower_fire_ballista":
        v += [tone(0.0, "sawtooth", 260.0, 120.0, 0.15, 0.18),
              noise_hit(0.0, 0.1, 900.0, "bandpass", 0.14, 2.5, seed),
              noise_hit(0.08, 0.08, 2200.0, "bandpass", 0.1, 3.0, seed + 1)]
    elif name == "tower_fire_arc":
        v += [noise_hit(0.0, 0.1, 2000.0, "highpass", 0.16, 1.0, seed),
              tone(0.0, "square", 1200.0, 400.0, 0.08, 0.06),
              tone(0.06, "square", 900.0, 300.0, 0.1, 0.04)]
    elif name == "tower_slow":
        v += [tone(0.0, "sine", 400.0, 200.0, 0.5, 0.12)]
        v += shimmer(0.0, [880.0, 1319.0], 0.12, 0.05, 0.4)
        v += [noise_hit(0.0, 0.3, 1500.0, "bandpass", 0.06, 3.0, seed)]
    elif name == "banner_aura":
        v += [pad(0.0, 220.0, 0.95, 0.08), tone(0.05, "sine", 440.0, 440.0, 0.8, 0.03)]
    elif name == "mage_heal":
        v += arp(0.0, [880.0, 1109.0, 1319.0, 1760.0], 0.05, "sine", 0.06)
    elif name == "skeleton_raise":
        v += [groan(0.0, 0.4, 0.1, 110.0, seed)]
        v += arp(0.15, [196.0, 247.0, 294.0], 0.08, "triangle", 0.06)
        v += [noise_hit(0.0, 0.4, 600.0, "bandpass", 0.08, 2.0, seed + 1)]
    elif name == "submerge":
        v += [noise_hit(0.0, 0.3, 300.0, "lowpass", 0.22, 1.0, seed),
              tone(0.0, "sine", 200.0, 80.0, 0.3, 0.12)]
    elif name == "hex_disable":
        v += [tone(0.0, "square", 300.0, 150.0, 0.4, 0.10),
              noise_hit(0.0, 0.35, 600.0, "bandpass", 0.08, 4.0, seed),
              tone(0.1, "sawtooth", 90.0, 60.0, 0.35, 0.06)]
    elif name == "leech_drain":
        v += [tone(0.0, "sawtooth", 120.0, 60.0, 0.4, 0.12),
              noise_hit(0.0, 0.4, 800.0, "lowpass", 0.1, 1.0, seed),
              tone(0.2, "sine", 240.0, 120.0, 0.25, 0.06)]
    elif name == "trap_trigger":
        v += [noise_hit(0.0, 0.2, 400.0, "lowpass", 0.4, 1.0, seed),
              tone(0.0, "sine", 120.0, 50.0, 0.15, 0.3),
              noise_hit(0.0, 0.06, 2500.0, "bandpass", 0.12, 3.0, seed + 1)]
    elif name == "tool_use":
        v += arp(0.0, [523.0, 659.0], 0.05, "triangle", 0.1)
        v += [noise_hit(0.0, 0.05, 1800.0, "bandpass", 0.1, 2.5, seed)]
    elif name == "freeze":
        v += [tone(0.0, "sine", 1800.0, 1200.0, 0.3, 0.08),
              noise_hit(0.0, 0.2, 5000.0, "highpass", 0.06, 1.0, seed)]
        v += shimmer(0.05, [1760.0, 2637.0], 0.1, 0.04, 0.3)
    elif name == "barricade_place":
        v += [noise_hit(0.0, 0.1, 900.0, "bandpass", 0.3, 2.0, seed),
              noise_hit(0.12, 0.12, 600.0, "lowpass", 0.25, 1.0, seed + 1),
              tone(0.0, "triangle", 300.0, 200.0, 0.15, 0.1)]
    elif name == "keg_blast":
        v += [noise_hit(0.0, 0.45, 500.0, "lowpass", 0.45, 1.0, seed),
              tone(0.0, "sine", 90.0, 35.0, 0.4, 0.4),
              noise_hit(0.0, 0.15, 1800.0, "bandpass", 0.15, 2.0, seed + 1)]
    elif name == "truce":
        v += [war_horn(0.0, 220.0, 0.55, 0.14)]
        v += arp(0.1, [440.0, 554.0, 659.0], 0.1, "triangle", 0.05)
    elif name == "level_up":
        v += arp(0.0, [523.0, 659.0, 784.0, 1047.0, 1319.0], 0.08, "triangle", 0.12)
        v += [tone(0.42, "triangle", 1568.0, 1568.0, 0.3, 0.08)]
    elif name == "chest_open":
        v += [swish(0.0, 0.2, 0.1, 0.8, seed)]
        v += bell(0.1, 880.0, 0.7, 0.18, seed + 1)
        v += arp(0.12, [659.0, 880.0, 1109.0, 1319.0], 0.09, "triangle", 0.07)
    elif name == "run_win":
        v += arp(0.0, [523.0, 659.0, 784.0, 1047.0], 0.18, "triangle", 0.14)
        v += [war_horn(0.72, 523.0, 0.9, 0.12)]
        v += war_drum(0.0, 0.4, seed)
        v += war_drum(0.72, 0.4, seed + 1)
        v += bell(0.9, 1047.0, 0.85, 0.12, seed + 2)
    elif name == "run_lose":
        v += arp(0.0, [392.0, 330.0, 262.0, 196.0], 0.25, "sawtooth", 0.12)
        v += [tone(0.75, "sine", 98.0, 49.0, 1.0, 0.22)]
        v += [groan(0.5, 0.9, 0.08, 110.0, seed)]
    else:
        raise KeyError(name)
    return v


# The 24 new rows have no prototype level to inherit, so each is set to a peak in the
# prototype's own band for its role (UI 0.1 to 0.2, weapon 0.3 to 0.5, explosion 0.5 to 0.6).
# The prototype rows are left at the prototype's own mix, because that mix is the acceptance
# criterion for T7.2 ("mixer levels match the prototype").
LEVELS = {
    "ui_tap": 0.10, "ui_open": 0.12, "ui_close": 0.12, "ui_deny": 0.16,
    "card_offer": 0.20, "card_pick": 0.20, "coin_drop": 0.10, "build_start": 0.20,
    "hero_hurt": 0.25, "hero_dash": 0.30, "hero_shout": 0.45, "hero_volley": 0.30,
    "falcon_cry": 0.30, "tower_fire_mortar": 0.50, "tower_fire_ballista": 0.35,
    "tower_fire_arc": 0.35, "tower_slow": 0.30, "banner_aura": 0.20,
    "skeleton_raise": 0.30, "submerge": 0.30, "hex_disable": 0.30, "leech_drain": 0.25,
    "trap_trigger": 0.45, "tool_use": 0.25, "freeze": 0.30, "barricade_place": 0.40,
    "keg_blast": 0.60, "truce": 0.40, "level_up": 0.40, "chest_open": 0.40,
    "run_win": 0.60, "run_lose": 0.50,
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx"))
    args = ap.parse_args()
    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)
    total = 0
    for i, (name, seconds, prov) in enumerate(TABLE):
        buf = dsp.mix(seconds, voices(name, seed=1000 + i))
        want = LEVELS.get(name)
        if want:
            peak = float(abs(buf).max()) if buf.size else 0.0
            if peak > 0.0:
                buf = buf * (want / peak)
        path = os.path.join(out_dir, name + ".wav")
        dsp.write_wav(path, buf, seconds)
        size = os.path.getsize(path)
        total += size
        peak = float(abs(buf).max()) if buf.size else 0.0
        print("%-20s %5.2fs %7d B  peak %.2f  %s" % (name, seconds, size, peak, prov))
    print("%d files, %d bytes (%.2f MB), %.2f s of audio" % (
        len(TABLE), total, total / 1048576.0, sum(r[1] for r in TABLE)))


if __name__ == "__main__":
    main()
