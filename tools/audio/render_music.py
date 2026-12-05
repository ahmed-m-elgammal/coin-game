"""Render the three music loops in docs/ASSETS.md 12.2 from the prototype's scheduler.

`music.ts` (pablitofernandez/coinkeep) composes one 16 bar piece in D minor and plays it with
a scheduler: flute, Karplus-Strong harp, string pad, cello, drum and tambourine, through a
generated hall reverb. This renders that composition offline, once, to the loop lengths the
manifest states.

Tempo: the prototype is 88 BPM, which makes a 16 bar pass 43.6 s and cannot land on the
manifest's 64 / 48 / 32 s at a whole number of bars. 90 BPM puts 24 bars at exactly 64.0 s,
18 at 48.0 s and 12 at 32.0 s, so every loop is a whole number of bars and the loop point is
bar 0, as the manifest asks. The composition is unchanged; it is 2.3% faster.

The loop is rendered as a circle, not as a clip that is cut at the end: the piece is played
twice into one buffer and the second pass is the one that ships, so every note and reverb
tail that ran off the end of the first pass has already sounded into the start of the
second, and the file ends at the level every other bar ends at. The lobby bed (`music_menu`)
also drops the kit and holds the pad and the bass across the bar line, so the loop point is
not a downbeat. `docs/AUDIO.md` has the seam measurements.

    python3 tools/audio/render_music.py [--out DIR]
"""

import argparse
import math
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy.signal import lfilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import dsp
from dsp import SR, Source

TEMPO = 90.0
EIGHTH = 60.0 / TEMPO / 2.0
BAR = EIGHTH * 8.0
VOLUME = 0.42          # music.ts VOLUME, relative to the prototype's overall volume
INTRO_BARS = 4
FADE = 0.2
# The lobby bed's balance. The kit is out, so the pad carries the bar line: it is the one
# layer that does not restart when the bar does, which is what keeps the loop point from
# being a downbeat. The harp and the flute sit under it rather than over it.
BED_PAD_VOL = 0.045
BED_HARP_VOL = 0.10
BED_FLUTE_VOL = 0.055

CH = {
    "Dm": {"bass": 38, "arp": [62, 65, 69]},
    "Bb": {"bass": 34, "arp": [58, 62, 65]},
    "C": {"bass": 36, "arp": [60, 64, 67]},
    "F": {"bass": 41, "arp": [65, 69, 72]},
    "A": {"bass": 33, "arp": [61, 64, 69]},
    "Gm": {"bass": 43, "arp": [62, 67, 70]},
}

A = [
    {"chord": "Dm", "notes": [(69, 2), (74, 2), (76, 1), (77, 1), (76, 2)]},
    {"chord": "Bb", "notes": [(74, 2), (70, 2), (72, 1), (74, 1), (77, 2)]},
    {"chord": "C", "notes": [(76, 3), (72, 1), (67, 2), (72, 2)]},
    {"chord": "Dm", "notes": [(74, 4), (69, 2), (-1, 2)]},
]
B = [
    {"chord": "F", "notes": [(77, 2), (81, 2), (79, 1), (77, 1), (76, 2)]},
    {"chord": "Gm", "notes": [(74, 2), (79, 2), (77, 1), (74, 1), (70, 2)]},
    {"chord": "C", "notes": [(76, 2), (79, 2), (77, 1), (76, 1), (74, 1), (72, 1)]},
    {"chord": "A", "notes": [(73, 4), (76, 2), (69, 2)]},
]
A2 = [A[0], A[1], A[2], {"chord": "Dm", "notes": [(74, 6), (-1, 2)]}]
SONG = A + B + A + A2
HARP_PATTERN = [0, 1, 2, 3, 2, 1, 2, 1]


def hz(midi):
    return 440.0 * math.pow(2.0, (midi - 69) / 12.0)


# --- instruments, mono, each with a pan ------------------------------------------------

def flute(t, f, dur, vol):
    """Sine plus a triangle, a breath of noise at the start, vibrato that arrives late."""
    n = int(round((dur + 0.1) * SR))
    idx = np.arange(n) / SR
    if dur > EIGHTH * 1.5:
        depth = np.clip((idx - dur * 0.35) / max(dur * 0.65, 1e-3), 0.0, 1.0) * f * 0.008
    else:
        depth = np.zeros(n)
    freq = f + depth * np.sin(2.0 * math.pi * 5.2 * idx)
    phase = np.cumsum(freq) / SR
    frac = phase - np.floor(phase)
    sig = np.sin(2.0 * math.pi * frac) + 0.35 * (4.0 * np.abs(frac - 0.5) - 1.0)
    sig = dsp.biquad(sig, "lowpass", 3200.0)
    sig *= dsp.envelope(
        n,
        [(0.0, dsp.FLOOR, "set"), (0.05, vol, "exp"), (max(0.05, dur - 0.08), vol, "set"),
         (dur + 0.06, dsp.FLOOR, "exp")],
    )
    breath = dsp.biquad(dsp.noise(int(round(0.1 * SR)), 41), "bandpass", f * 2.0, 3.0)
    breath *= dsp.envelope(int(round(0.1 * SR)), [(0.0, vol * 0.5, "set"), (0.09, dsp.FLOOR, "exp")])
    return [(t, sig, 0.0), (t, breath, 0.0)]


_STRINGS = {}


def pluck(midi, seed):
    """Karplus-Strong, exactly as music.ts `pluck`: smoothed noise, 0.996 decay, 1.8 s."""
    if midi in _STRINGS:
        return _STRINGS[midi]
    f = hz(midi)
    n_str = max(2, int(round(SR / f)))
    length = int(SR * 1.8)
    rng = np.random.default_rng(seed)
    y = np.zeros(length)
    prev = 0.0
    exc = rng.uniform(-1.0, 1.0, n_str)
    for i in range(n_str):
        prev = prev * 0.5 + exc[i] * 0.5
        y[i] = prev
    a = np.zeros(n_str + 2)
    a[0] = 1.0
    a[n_str] = -0.996 * 0.5
    a[n_str + 1] = -0.996 * 0.5
    y = lfilter([1.0], a, y)
    peak = float(np.max(np.abs(y))) or 1.0
    y /= peak
    fade = int(SR * FADE)
    y[length - fade:] *= np.linspace(1.0, 0.0, fade)
    rate = f * (n_str + 0.5) / SR
    _STRINGS[midi] = (y, rate)
    return _STRINGS[midi]


def harp(t, midi, vol):
    buf, rate = pluck(midi, 500 + midi)
    n_out = int(buf.shape[0] / rate)
    idx = np.arange(n_out) * rate
    sig = np.interp(idx, np.arange(buf.shape[0]), buf) * vol
    return [(t, sig, -0.15)]


def pad(t, f, dur, vol):
    n = int(round((dur + 0.3) * SR))
    sig = np.zeros(n)
    for det in (-7.0, 6.0):
        sig += dsp.oscillator("sawtooth", n, f, None, "exp", det)
    sig = dsp.biquad(sig, "lowpass", 1100.0, 0.5)
    sig *= dsp.envelope(
        n,
        [(0.0, dsp.FLOOR, "set"), (dur * 0.3, vol, "exp"), (dur * 0.8, vol, "set"),
         (dur + 0.25, dsp.FLOOR, "exp")],
    )
    return [(t, sig, -0.3)]


def cello(t, f, dur, vol):
    n = int(round((dur + 0.05) * SR))
    sig = dsp.biquad(dsp.oscillator("sawtooth", n, f, None), "lowpass", 450.0, 0.7)
    sig *= dsp.envelope(
        n,
        [(0.0, dsp.FLOOR, "set"), (0.08, vol, "exp"), (dur * 0.7, vol * 0.8, "set"),
         (dur, dsp.FLOOR, "exp")],
    )
    return [(t, sig, 0.1)]


def drum(t, vol):
    n = int(round(0.37 * SR))
    sig = dsp.oscillator("sine", n, 110.0, 55.0)
    sig *= dsp.envelope(n, [(0.0, vol, "set"), (0.35, dsp.FLOOR, "exp")])
    skin = dsp.biquad(dsp.noise(int(round(0.08 * SR)), 77), "lowpass", 600.0)
    skin *= dsp.envelope(int(round(0.08 * SR)), [(0.0, vol * 0.4, "set"), (0.06, dsp.FLOOR, "exp")])
    return [(t, sig, 0.0), (t, skin, 0.0)]


def shaker(t, vol):
    n = int(round(0.14 * SR))
    sig = dsp.biquad(dsp.noise(n, 91), "highpass", 6500.0)
    sig *= dsp.envelope(n, [(0.0, dsp.FLOOR, "set"), (0.015, vol, "exp"), (0.12, dsp.FLOOR, "exp")])
    return [(t, sig, 0.35)]


# --- the scheduler --------------------------------------------------------------------

def bar_voices(index, t0, intro, transpose=0, boss=False, kit=True, bed=False):
    """One bar of the piece, as music.ts `playBar` lays it out.

    `bed` is the lobby arrangement: no kit, the melody and the harp back a few dB, and the
    pad and the bass held past the end of the bar so the bar line carries across instead of
    being marked by a hit.
    """
    bar = SONG[index % len(SONG)]
    ch = CH[bar["chord"]]
    out = []
    if not intro:
        t = t0
        for note, length in bar["notes"]:
            if note >= 0:
                vol = BED_FLUTE_VOL if bed else 0.075
                out += flute(t, hz(note + transpose), length * EIGHTH * 0.95, vol)
            t += length * EIGHTH
    harp_notes = list(ch["arp"]) + [ch["arp"][0] + 12]
    harp_vol = BED_HARP_VOL if bed else 0.16
    for i in range(8):
        accent = 1.0 if i in (0, 4) else 0.7
        out += harp(t0 + i * EIGHTH, harp_notes[HARP_PATTERN[i]] + transpose, harp_vol * accent)
    hold = BAR * 1.05 if bed else BAR
    pad_vol = BED_PAD_VOL if bed else 0.022
    for note in ch["arp"]:
        out += pad(t0, hz(note - 12 + transpose), hold, pad_vol)
    if bed:
        # one held root for the bar instead of two half bars: the floor under a bed does not
        # rest on the bar line, and the release overlaps the next bar's attack
        out += cello(t0, hz(ch["bass"] + transpose), hold, 0.1)
    else:
        out += cello(t0, hz(ch["bass"] + transpose), EIGHTH * 4, 0.1)
        out += cello(t0 + EIGHTH * 4, hz(ch["bass"] + 7 + transpose), EIGHTH * 4, 0.08)
    if kit and not intro:
        out += drum(t0, 0.3)
        out += drum(t0 + EIGHTH * 4, 0.18)
        if index % 4 == 3:
            out += drum(t0 + EIGHTH * 7, 0.14)
        out += shaker(t0 + EIGHTH * 2, 0.025)
        out += shaker(t0 + EIGHTH * 6, 0.025)
    if boss:
        # the boss loop keeps the piece but drives it: a drum on every beat and a low pedal
        for i in range(8):
            out += drum(t0 + i * EIGHTH, 0.22 if i % 2 else 0.3)
        out += cello(t0, hz(ch["bass"] - 12 + transpose), BAR, 0.09)
    return out


def render_track(bars, start_bar=0, intro=False, transpose=0, boss=False, gain=1.0, seed=7,
                 kit=True, bed=False):
    """`bars` bars from `start_bar`, rendered as a circle so the loop has no seam.

    The loop is played twice into one buffer and the second pass is the one that ships. By
then every note and every reverb tail that ran off the end of the first pass has already
sounded into the start of the second, so the second pass is what the loop sounds like after
it has been running: its first bar starts on the first bar's reverb, and its last bar ends at
the level every other bar ends at. Folding the tail back on top as well would double the
reverb at the head, which is a level bump at the seam - the one thing a bed may not have.
    """
    total = int(round(bars * BAR * SR))
    tail = int(round(3.0 * SR))
    buf_l = np.zeros(total * 2 + tail)
    buf_r = np.zeros(total * 2 + tail)
    for b in range(bars * 2):
        t0 = b * BAR
        for (t, sig, pan) in bar_voices(start_bar + b, t0, intro and b < INTRO_BARS, transpose,
                                       boss, kit, bed):
            start = int(round(t * SR))
            if start >= buf_l.shape[0]:
                continue
            take = min(sig.shape[0], buf_l.shape[0] - start)
            buf_l[start:start + take] += sig[:take] * (1.0 - max(pan, 0.0))
            buf_r[start:start + take] += sig[:take] * (1.0 + min(pan, 0.0))
    out_l = dsp.reverb(buf_l, seed=seed)
    out_r = dsp.reverb(buf_r, seed=seed + 4)
    return out_l[total:total * 2] * gain, out_r[total:total * 2] * gain


def write_ogg(path, left, right, quality=5):
    frames = np.stack([left, right], axis=1).astype("<f4").tobytes()
    cmd = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
        "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "pipe:0",
        "-c:a", "libvorbis", "-q:a", str(quality), path,
    ]
    subprocess.run(cmd, input=frames, check=True)
    return path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "music"))
    args = ap.parse_args()
    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    tracks = [
        # file, bars, start bar, intro, transpose, boss, gain, stated length, kit, bed
        ("music_run", 24, 0, True, 0, False, 1.0, 64.0, True, False),
        # the lobby bed: the same piece with the kit out and the harmony held across the bar
        ("music_menu", 18, 4, False, 0, False, 0.62, 48.0, False, True),
        ("music_boss", 12, 0, False, -2, True, 1.0, 32.0, True, False),
    ]
    total = 0
    for name, bars, start, intro, transpose, boss, gain, stated, kit, bed in tracks:
        left, right = render_track(bars, start, intro, transpose, boss, gain * VOLUME, 7, kit, bed)
        path = os.path.join(out_dir, name + ".ogg")
        write_ogg(path, left, right)
        size = os.path.getsize(path)
        total += size
        peak = float(max(np.max(np.abs(left)), np.max(np.abs(right))))
        print("%-12s %d bars  %.1fs (stated %.1fs)  %8d B  peak %.2f" % (
            name, bars, left.shape[0] / SR, stated, size, peak))
    print("3 files, %d bytes (%.2f MB), %.1f s of audio" % (total, total / 1048576.0, 144.0))


if __name__ == "__main__":
    main()
