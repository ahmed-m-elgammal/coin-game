"""Offline rendering of the prototype's synth, in numpy.

The prototype (pablitofernandez/coinkeep, src/audio.ts and src/music.ts) synthesises every
sound in WebAudio at play time. Port plan 2.8 renders that synth once, offline, so the shipped
game plays files instead of scheduling a graph on a single threaded web build.

This module is the offline equivalent of the WebAudio nodes the prototype uses: an
OscillatorNode with a frequency ramp, a BufferSource of white noise, a BiquadFilter, a
GainNode driven by setValueAtTime / linearRampToValueAtTime / exponentialRampToValueAtTime,
a ConvolverNode for the music's hall reverb, and a DynamicsCompressorNode on the master.

Everything is deterministic: every noise source takes a seed, so a re-render of the same
recipe writes byte identical files.

    python3 tools/audio/render_sfx.py     # assets/audio/sfx/*.wav
    python3 tools/audio/render_music.py   # assets/audio/music/*.ogg
"""

import math
import wave

import numpy as np
from scipy.signal import fftconvolve, lfilter

SR = 44100
TWO_PI = 2.0 * math.pi
FLOOR = 1e-4  # the prototype's exponential ramp floor


# --- envelopes ------------------------------------------------------------------------

def _segment_times(n, segments):
    """Sample index for each segment boundary, from (t0, t1) pairs in seconds."""
    return [(int(round(t0 * SR)), int(round(t1 * SR))) for t0, t1 in segments]


def envelope(n, points):
    """A GainNode's automation, as an array of n samples.

    `points` is a list of (time, value, mode) where mode is how the value gets *to* that
    point from the one before it: "exp" is exponentialRampToValueAtTime, "lin" is
    linearRampToValueAtTime, "set" is setValueAtTime (no ramp). The first point is the value
    at t=0. Values after the last point hold.
    """
    out = np.full(n, float(points[-1][1]), dtype=np.float64)
    times = np.arange(n, dtype=np.float64) / SR
    for i in range(1, len(points)):
        t0, v0, _ = points[i - 1]
        t1, v1, mode = points[i]
        if t1 <= t0:
            continue
        mask = (times >= t0) & (times < t1)
        if not mask.any():
            continue
        u = (times[mask] - t0) / (t1 - t0)
        if mode == "exp":
            a = max(abs(v0), FLOOR)
            b = max(abs(v1), FLOOR)
            vals = a * np.power(b / a, u)
        elif mode == "lin":
            vals = v0 + (v1 - v0) * u
        else:  # "set": hold the previous value until the new one lands
            vals = np.full(u.shape, v0)
        out[mask] = vals
    return out


# --- oscillators ----------------------------------------------------------------------

def phase_from_freq(freq):
    """Running phase for a per-sample frequency array, in cycles."""
    return np.cumsum(freq) / SR


def _wave(kind, phase):
    frac = phase - np.floor(phase)
    if kind == "sine":
        return np.sin(TWO_PI * frac)
    if kind == "square":
        return np.where(frac < 0.5, 1.0, -1.0)
    if kind == "triangle":
        return 4.0 * np.abs(frac - 0.5) - 1.0
    if kind == "sawtooth":
        return 2.0 * frac - 1.0
    raise ValueError("unknown oscillator type %r" % kind)


def oscillator(kind, n, f0, f1=None, curve="exp", detune_cents=0.0, vibrato=None):
    """An OscillatorNode: a constant pitch, or a ramp from f0 to f1 over the whole length.

    `vibrato` is (rate_hz, depth_hz) added to the frequency, the way the prototype connects
    an LFO to `frequency`.
    """
    t = np.arange(n, dtype=np.float64) / SR
    if f1 is None or f1 == f0:
        freq = np.full(n, float(f0))
    elif curve == "exp":
        freq = f0 * np.power(max(f1, 1.0) / f0, t / t[-1])
    else:
        freq = f0 + (f1 - f0) * (t / t[-1])
    if detune_cents:
        freq = freq * math.pow(2.0, detune_cents / 1200.0)
    if vibrato is not None:
        rate, depth = vibrato
        freq = freq + depth * np.sin(TWO_PI * rate * t)
    return _wave(kind, phase_from_freq(freq))


# --- filters --------------------------------------------------------------------------

def _biquad_coeffs(kind, freq, q=1.0, gain_db=0.0, sr=SR):
    w0 = TWO_PI * min(max(freq, 10.0), sr * 0.45) / sr
    cos_w0 = math.cos(w0)
    sin_w0 = math.sin(w0)
    alpha = sin_w0 / (2.0 * max(q, 1e-3))
    a0 = 1.0 + alpha
    if kind == "lowpass":
        b0 = (1.0 - cos_w0) / 2.0
        b1 = 1.0 - cos_w0
        b2 = b0
        a1 = -2.0 * cos_w0
        a2 = 1.0 - alpha
    elif kind == "highpass":
        b0 = (1.0 + cos_w0) / 2.0
        b1 = -(1.0 + cos_w0)
        b2 = b0
        a1 = -2.0 * cos_w0
        a2 = 1.0 - alpha
    elif kind == "bandpass":
        b0 = alpha
        b1 = 0.0
        b2 = -alpha
        a1 = -2.0 * cos_w0
        a2 = 1.0 - alpha
    elif kind == "peaking":
        a = math.pow(10.0, gain_db / 40.0)
        b0 = 1.0 + alpha * a
        b1 = -2.0 * cos_w0
        b2 = 1.0 - alpha * a
        a1 = -2.0 * cos_w0
        a2 = 1.0 - alpha / a
    else:
        raise ValueError("unknown filter %r" % kind)
    return (
        np.array([b0, b1, b2]) / a0,
        np.array([1.0, a1 / a0, a2 / a0]),
    )


def biquad(signal, kind, freq, q=1.0, gain_db=0.0):
    """A BiquadFilterNode with fixed coefficients."""
    b, a = _biquad_coeffs(kind, freq, q, gain_db)
    return lfilter(b, a, signal)


def biquad_ramp(signal, kind, f0, f1, q=1.0, curve="exp"):
    """A BiquadFilterNode whose `frequency` is automated: blockwise coefficients."""
    n = signal.shape[0]
    out = np.zeros(n)
    block = 128
    zi = np.zeros(2)
    for start in range(0, n, block):
        end = min(start + block, n)
        u = start / max(n - 1, 1)
        if curve == "exp":
            f = f0 * math.pow(f1 / f0, u)
        else:
            f = f0 + (f1 - f0) * u
        b, a = _biquad_coeffs(kind, f, q)
        out[start:end], zi = lfilter(b, a, signal[start:end], zi=zi)
    return out


# --- the prototype's building blocks --------------------------------------------------

class Source:
    """A rendered voice: a signal and the time it starts."""

    __slots__ = ("t", "signal")

    def __init__(self, t, signal):
        self.t = t
        self.signal = signal


def noise(n, seed):
    rng = np.random.default_rng(seed)
    return rng.uniform(-1.0, 1.0, n)


def tone(t, kind, f0, f1, dur, vol, detune=0.0, vibrato=None):
    """audio.ts `tone`: a sweep with a fast exponential envelope."""
    n = int(round(dur * SR))
    sig = oscillator(kind, n, f0, f1, "exp", detune, vibrato)
    sig *= envelope(n, [(0.0, FLOOR, "set"), (0.005, vol, "exp"), (dur, FLOOR, "exp")])
    return Source(t, sig)


def noise_hit(t, dur, freq, kind, vol, q=1.0, seed=0):
    """audio.ts `noiseHit`: a filtered noise burst, gain falling exponentially."""
    n = int(round(dur * SR))
    sig = biquad(noise(n, seed), kind, freq, q)
    sig *= envelope(n, [(0.0, vol, "set"), (dur, FLOOR, "exp")])
    return Source(t, sig)


def arp(t, notes, step, kind, vol):
    """audio.ts `arp`: short notes, each twice the step long."""
    out = []
    for i, f in enumerate(notes):
        out.append(tone(t + i * step, kind, f, f, step * 2.2, vol))
    return out


def swish(t, dur, vol, r=1.0, seed=0):
    """audio.ts `swish`: band passed noise rising fast, the blade cutting the air."""
    n = int(round(dur * SR))
    sig = biquad_ramp(noise(n, seed), "bandpass", 700.0 * r, 3200.0 * r, 2.5)
    sig *= envelope(
        n,
        [(0.0, FLOOR, "set"), (dur * 0.45, vol, "exp"), (dur, FLOOR, "exp")],
    )
    return Source(t, sig)


def groan(t, dur, vol, f0, seed=0):
    """audio.ts `groan`: a falling saw through two dark vowel formants."""
    n = int(round(dur * SR))
    sig = oscillator("sawtooth", n, f0, f0 * 0.55)
    sig = biquad_ramp(sig, "bandpass", 550.0, 380.0, 4.0, "lin")
    sig = biquad(sig, "lowpass", 1100.0)
    sig *= envelope(n, [(0.0, FLOOR, "set"), (0.04, vol, "exp"), (dur, FLOOR, "exp")])
    return Source(t, sig)


def war_drum(t, vol, seed=0):
    """audio.ts `warDrum`: a skin drum, a falling sine plus the hand on the skin."""
    return [
        tone(t, "sine", 95.0, 48.0, 0.45, vol),
        noise_hit(t, 0.12, 350.0, "lowpass", vol * 0.5, 1.0, seed),
    ]


def war_horn(t, f, dur, vol):
    """audio.ts `warHorn`: three detuned saws, a brassy peaking formant and a slow blow."""
    n = int(round(dur * SR))
    sig = np.zeros(n)
    for det in (-8.0, 0.0, 7.0):
        sig += oscillator(
            "sawtooth", n, f * 0.94, f, "exp", det, (4.8, f * 0.006)
        )
    sig /= 3.0
    sig = biquad(sig, "peaking", 650.0, 1.2, 8.0)
    sig = biquad_ramp(sig, "lowpass", 350.0, 1500.0, 0.707, "lin")
    tail = biquad_ramp(
        np.concatenate([np.zeros(int(round(dur * 0.25 * SR))), sig[int(round(dur * 0.25 * SR)):]]),
        "lowpass",
        1500.0,
        400.0,
        0.707,
        "lin",
    )
    sig = np.where(np.arange(n) < int(round(dur * 0.25 * SR)), sig, tail)
    sig *= envelope(
        n,
        [(0.0, FLOOR, "set"), (0.2, vol, "exp"), (dur * 0.75, vol, "set"), (dur, FLOOR, "exp")],
    )
    return Source(t, sig)


def horn(t, notes, dur):
    """audio.ts `horn`: one filtered saw per note, the boss arrival."""
    out = []
    for f in notes:
        n = int(round(dur * SR))
        sig = oscillator("sawtooth", n, f * 0.97, f, "lin")
        sig = biquad(sig, "lowpass", 900.0)
        sig *= envelope(
            n,
            [
                (0.0, FLOOR, "set"),
                (0.12, 0.12, "lin"),
                (dur * 0.7, 0.12, "set"),
                (dur, FLOOR, "exp"),
            ],
        )
        out.append(Source(t, sig))
    return out


# --- mixing ---------------------------------------------------------------------------

def mix(seconds, sources, gain=1.0, tail=True):
    """Sum every voice into one buffer of exactly `seconds` worth of samples."""
    n = int(round(seconds * SR))
    buf = np.zeros(n)
    for src in sources:
        if src is None:
            continue
        start = int(round(src.t * SR))
        if start >= n:
            continue
        sig = src.signal
        take = min(sig.shape[0], n - start)
        if take <= 0:
            continue
        buf[start:start + take] += sig[:take]
    buf *= gain
    if tail:
        buf = soft_clip(buf)
    return buf


def soft_clip(x):
    """The compressor's job at render time: keep the file inside full scale, no hard edges."""
    peak = float(np.max(np.abs(x))) if x.size else 0.0
    if peak > 0.99:
        x = np.tanh(x * (1.0 / peak) * 1.6) / math.tanh(1.6) * 0.99
    return x


def reverb(x, seconds=2.4, wet=0.35, seed=7):
    """The music's ConvolverNode: noise that fades out in `seconds`, mixed in at `wet`."""
    rng = np.random.default_rng(seed)
    n_ir = int(round(seconds * SR))
    ir = rng.uniform(-1.0, 1.0, n_ir) * np.power(1.0 - np.arange(n_ir) / n_ir, 3.0)
    ir /= np.sqrt(np.sum(ir ** 2))
    wet_sig = fftconvolve(x, ir)[: x.shape[0]]
    return x + wet_sig * wet


# --- files ----------------------------------------------------------------------------

def write_wav(path, samples, seconds):
    """Mono, 44.1 kHz, 16 bit, exactly `seconds` long (ASSETS.md 12.1)."""
    n = int(round(seconds * SR))
    x = np.zeros(n)
    take = min(samples.shape[0], n)
    x[:take] = samples[:take]
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(pcm.tobytes())
    return path
