"""Synthesises every sound of the duel from nothing (numpy + scipy only, no samples).

    python tools/audio/synth.py [group-prefix ...]     # all groups, or only those whose name starts with a prefix

Writes 44.1 kHz 16-bit WAV files to assets/audio/ and a manifest (assets/audio/manifest.json).
Everything is seeded: the same script gives the same files. Loops are periodic by construction
(noise shaped in the frequency domain, envelopes built from sines that fit the loop, events wrapped
round the end), and carry a `smpl` chunk so Godot's importer marks them as looping.

Design notes are in docs/audio_plan.md. Melodic material (the stingers and the music bed) is our own:
a five-note scale on D (D Eb G A Bb), phrases written for this game.
"""
import json
import os
import struct
import sys
import zlib

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
TAU = 2.0 * np.pi


# ------------------------------------------------------------------ building blocks

def db(x):
    return 10.0 ** (x / 20.0)


def secs(dur):
    return np.arange(int(round(dur * SR))) / SR


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "lowpass", fs=SR, output="sos"), x, axis=0)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "highpass", fs=SR, output="sos"), x, axis=0)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], "bandpass", fs=SR, output="sos"), x, axis=0)


def decay(n, tau):
    return np.exp(-np.arange(n) / (tau * SR))


def fade(x, t_in=0.0005, t_out=0.008):
    x = np.array(x, dtype=float)
    a = max(1, int(t_in * SR))
    b = max(1, int(t_out * SR))
    ramp_in = np.linspace(0.0, 1.0, a)
    ramp_out = np.linspace(1.0, 0.0, b) ** 2
    if x.ndim == 2:
        ramp_in = ramp_in[:, None]
        ramp_out = ramp_out[:, None]
    x[:a] *= ramp_in
    x[-b:] *= ramp_out
    return x


def put(buf, x, at, gain=1.0):
    """Adds x into buf starting at `at` seconds (clipped at the end of buf)."""
    i = int(round(at * SR))
    n = min(len(x), len(buf) - i)
    if n > 0:
        buf[i:i + n] += x[:n] * gain


def put_wrap(buf, x, at, gain=1.0):
    """Adds x into buf at `at` seconds; what runs past the end comes back in at the start (loops)."""
    n = len(buf)
    i = int(round(at * SR)) % n
    idx = (i + np.arange(len(x))) % n
    np.add.at(buf, idx, x * gain)


def svf_band(x, fc, q):
    """State-variable band-pass whose centre `fc` (array, Hz) moves per sample. q = 1 / Q."""
    f = 2.0 * np.sin(np.pi * np.minimum(fc, SR / 6.5) / SR)
    low = 0.0
    band = 0.0
    out = np.empty(len(x))
    for i in range(len(x)):
        low += f[i] * band
        high = x[i] - low - q * band
        band += f[i] * high
        out[i] = band
    return out


def glide(f_from, f_to, n, tau):
    """Phase of a tone that falls (or rises) exponentially from f_from to f_to."""
    f = f_to + (f_from - f_to) * decay(n, tau)
    return TAU * np.cumsum(f) / SR


def _delay_loop(x, d, g, direct):
    """y[n] = direct * x[n] + x[n - d] + g * y[n - d]: a comb (direct 0) or an all-pass (direct -g), a block at a time."""
    y = direct * x
    for i in range(d, len(x), d):
        k = min(d, len(x) - i)
        y[i:i + k] += x[i - d:i - d + k] + g * y[i - d:i - d + k]
    return y


def reverb(x, mix=0.12, rt=0.6, seed=0, tone=5000.0, tail=None):
    """Small Schroeder reverb (four combs, two all-passes). Pads the input so the tail can ring."""
    if x.ndim == 2:
        return np.stack([reverb(x[:, c], mix, rt, seed + c * 3 + 1, tone, tail) for c in range(2)], axis=1)
    pad = int((rt * 0.9 if tail is None else tail) * SR)
    x = np.concatenate([x, np.zeros(pad)])
    wet = np.zeros(len(x))
    for d0 in (1557, 1617, 1491, 1422, 1277):
        d = int(d0 * (1.0 + 0.023 * seed))
        wet += _delay_loop(x, d, 10.0 ** (-3.0 * d / SR / rt), 0.0)
    for d0 in (225, 556, 341):
        wet = _delay_loop(wet, int(d0 * (1.0 + 0.031 * seed)), 0.5, -0.5)
    wet = lp(wet, tone) / 5.0
    return x + mix * wet


def reverb_loop(x, mix, rt, seed=0, tone=4000.0):
    """Reverb for a loop: runs the loop twice and keeps the second pass, so the tail wraps round."""
    n = len(x)
    y = reverb(np.concatenate([x, x], axis=0), mix, rt, seed, tone, tail=0.0)
    return y[n:2 * n]


def pan(x, p):
    """Mono to stereo, p from -1 (left) to 1 (right), equal power."""
    a = (p + 1.0) * np.pi / 4.0
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1)


def norm(x, peak_db):
    return x * (db(peak_db) / max(np.max(np.abs(x)), 1e-9))


def trim(x, floor_db=-66.0, keep=0.01):
    """Cuts the silent end off a one-shot."""
    mono = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    loud = np.nonzero(mono > db(floor_db) * np.max(mono))[0]
    if len(loud) == 0:
        return x
    return x[:min(len(x), loud[-1] + int(keep * SR))]


def pnoise(n, r, shape):
    """Noise that is exactly periodic over n samples; `shape(freqs)` gives the gain per frequency."""
    spec = np.fft.rfft(r.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    y = np.fft.irfft(spec * shape(freqs), n)
    return y / max(np.max(np.abs(y)), 1e-9)


def band_shape(lo, hi, slope=4.0, tilt=0.0):
    """Smooth band between lo and hi (Hz) with an optional spectral tilt (gain ~ f ** tilt)."""
    def shape(f):
        f = np.maximum(f, 1.0)
        g = 1.0 / np.sqrt(1.0 + (lo / f) ** (2 * slope)) / np.sqrt(1.0 + (f / hi) ** (2 * slope))
        return g * f ** tilt
    return shape


def pwobble(n, r, k_lo, k_hi, power=1.0):
    """A slow periodic control signal in 0..1: a sum of sines that each fit the loop a whole number of times."""
    spec = np.zeros(n // 2 + 1, dtype=complex)
    k = np.arange(k_lo, k_hi + 1)
    spec[k] = np.exp(1j * TAU * r.random(len(k))) / k ** 0.7
    y = np.fft.irfft(spec, n)
    y = (y - y.min()) / (y.max() - y.min())
    return y ** power


def pluck(f0, dur, r, t60=2.5, bright=0.6, where=0.18):
    """A plucked string (Karplus-Strong with a tuned fractional delay), as one IIR filter."""
    n = int(dur * SR)
    period = SR / f0
    whole = int(np.floor(period - 0.5))
    frac = period - 0.5 - whole
    g = 10.0 ** (-3.0 / (f0 * t60))
    burst = r.uniform(-1.0, 1.0, whole)
    burst = lp(np.concatenate([burst, burst]), 1500.0 + 7000.0 * bright)[whole:]
    burst -= burst.mean()
    burst = burst - 0.7 * np.roll(burst, max(1, int(whole * where)))      # where along the string it is plucked
    exc = np.zeros(n)
    exc[:whole] = burst
    a = np.zeros(whole + 3)
    a[0] = 1.0
    a[whole] = -g * 0.5 * (1.0 - frac)
    a[whole + 1] = -g * 0.5
    a[whole + 2] = -g * 0.5 * frac
    y = signal.lfilter([1.0], a, exc)
    # the plectrum's click and a little wood under the string
    click = hp(r.standard_normal(n), 2500.0) * decay(n, 0.004) * 0.25
    y = y / max(np.max(np.abs(y)), 1e-9) + click
    y += 0.25 * bp(y, max(60.0, f0 * 0.45), f0 * 0.9) * decay(n, 0.25)
    return fade(y, 0.0005, 0.03)


def note(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


# our scale on D: D Eb G A Bb
D3, A3, D4, EB4, G4, A4, BB4, D5, EB5, G5, A5 = 50, 57, 62, 63, 67, 69, 70, 74, 75, 79, 81


# ------------------------------------------------------------------ steel

BAR = (1.0, 2.756, 5.404, 8.933, 13.344, 18.64)      # free bar modes


def ring(n, f0, r, length, bright=1.0, modes=6):
    """One blade ringing: bar modes plus a few stray ones, each a slightly detuned pair (it beats)."""
    t = np.arange(n) / SR
    y = np.zeros(n)
    ratios = list(BAR[:modes]) + [r.uniform(1.3, 1.9), r.uniform(3.2, 4.4), r.uniform(6.2, 7.6)]
    for k, ratio in enumerate(sorted(ratios)):
        f = f0 * ratio * (1.0 + r.normal(0.0, 0.006))
        if f > 17000.0:
            continue
        amp = r.uniform(0.45, 1.0) * bright ** (k * 0.5) / (1.0 + 0.22 * k)
        tau = length / (1.0 + 0.40 * k) * r.uniform(0.8, 1.2)
        beat = f * r.uniform(0.0015, 0.005)
        ph = r.random(2) * TAU
        y += amp * np.exp(-t / tau) * (np.sin(TAU * f * t + ph[0]) + 0.6 * np.sin(TAU * (f + beat) * t + ph[1]))
    return y


def thunk(n, r, f_from=190.0, f_to=105.0, tau=0.035, noise=0.6):
    """The body under an impact: a short falling tone and a low noise burst."""
    y = np.sin(glide(f_from, f_to, n, 0.02)) * decay(n, tau)
    y += noise * bp(r.standard_normal(n), 140.0, 520.0) * decay(n, tau * 0.7)
    return y


def clash(r, kind="clash"):
    """Steel on steel: the click of contact, two blades ringing, the thunk of the arms behind them."""
    if kind == "parry":
        dur, f0, length, bright, body = r.uniform(1.25, 1.5), r.uniform(1700.0, 2200.0), r.uniform(0.42, 0.55), 1.5, 0.12
    elif kind == "heavy":
        dur, f0, length, bright, body = r.uniform(0.95, 1.1), r.uniform(800.0, 1000.0), r.uniform(0.22, 0.28), 1.1, 0.7
    else:
        dur, f0, length, bright, body = r.uniform(0.6, 0.85), r.uniform(1150.0, 1600.0), r.uniform(0.15, 0.22), 1.3, 0.32
    n = int(dur * SR)
    y = ring(n, f0, r, length, bright) + 0.8 * ring(n, f0 * r.uniform(1.12, 1.31), r, length * 0.8, bright)
    y /= np.max(np.abs(y))
    # the edge bites and skips once: a second, smaller contact a few hundredths later
    if r.random() < 0.6:
        skip = np.zeros(n)
        put(skip, y * 0.35, r.uniform(0.012, 0.028))
        y += skip
    click = hp(r.standard_normal(n), 3200.0) * decay(n, 0.0035) * 1.3
    grit = bp(r.standard_normal(n), 2500.0, 9000.0) * decay(n, 0.03) * 0.25      # the edges grinding for an instant
    low = thunk(n, r, 190.0 if kind != "heavy" else 150.0, 105.0 if kind != "heavy" else 62.0,
                0.035 if kind != "heavy" else 0.11) * body
    if kind == "heavy":
        low += 0.35 * lp(r.standard_normal(n), 900.0) * decay(n, 0.05)          # the guard giving way
    y = y * 0.8 + click + grit + low
    y = np.tanh(y * 1.2)
    return trim(fade(reverb(y, 0.10, 0.55 if kind != "parry" else 0.9, int(r.integers(0, 4)))))


def scrape(r):
    """Blade sliding on blade: stick-slip grain on a set of high, narrow steel resonances that rise."""
    dur = r.uniform(0.42, 0.6)
    n = int(dur * SR)
    t = np.arange(n) / SR
    pos = t / dur
    x = r.standard_normal(n)
    # stick-slip: a rough rectified rumble, faster toward the end as the blades slide apart
    rate = 70.0 * (1.0 + 1.4 * pos) * (1.0 + 0.2 * lp(r.standard_normal(n), 30.0))
    saw = (np.cumsum(rate) / SR) % 1.0
    grain = (1.0 - saw) ** 3 * (0.6 + 0.4 * lp(r.standard_normal(n), 400.0) ** 2)
    y = np.zeros(n)
    for f0 in r.uniform(2100.0, 7000.0, 5):
        fc = f0 * (1.0 + 0.22 * pos)
        y += svf_band(x * grain, fc, 0.05) * r.uniform(0.5, 1.0)
    y += 0.3 * hp(x, 6000.0) * grain
    env = np.minimum(1.0, t / 0.012) * (1.0 - pos) ** 0.8
    y = y * env
    y /= np.max(np.abs(y))
    y += 0.5 * hp(r.standard_normal(n), 3000.0) * decay(n, 0.004) + 0.3 * ring(n, r.uniform(1500.0, 2100.0), r, 0.12)
    return trim(fade(reverb(y, 0.08, 0.4, 1)))


# ------------------------------------------------------------------ air

def whoosh(r, weight):
    """A blade through the air: noise through a band that sweeps up to the fastest point and back down."""
    if weight == "light":
        dur, f_lo, f_peak, f_end, body, flutter = r.uniform(0.20, 0.26), 800.0, r.uniform(2500.0, 3200.0), 1200.0, 0.0, 0.0
    elif weight == "medium":
        dur, f_lo, f_peak, f_end, body, flutter = r.uniform(0.30, 0.37), 520.0, r.uniform(1700.0, 2200.0), 750.0, 0.15, 0.08
    else:
        dur, f_lo, f_peak, f_end, body, flutter = r.uniform(0.46, 0.56), 300.0, r.uniform(1050.0, 1400.0), 420.0, 0.45, 0.16
    n = int(dur * SR)
    pos = np.arange(n) / n
    top = r.uniform(0.36, 0.48)
    left = np.exp(-((pos - top) / 0.20) ** 2)
    right = np.exp(-((pos - top) / 0.27) ** 2)
    bell = np.where(pos < top, left, right)
    fc = np.where(pos < top, f_lo + (f_peak - f_lo) * left ** 0.8, f_end + (f_peak - f_end) * right ** 0.8)
    x = r.standard_normal(n)
    y = lp(svf_band(x, fc, 0.40), 7000.0) * bell ** 1.2
    y += 0.35 * lp(svf_band(r.standard_normal(n), fc * 1.8, 0.6), 8000.0) * bell ** 2.0     # the thin edge of the sound
    y += 0.05 * bp(r.standard_normal(n), 4000.0, 9000.0) * bell ** 2.5
    if body > 0.0:
        y += body * 2.0 * bp(r.standard_normal(n), 110.0, 420.0) * bell
    if flutter > 0.0:
        y *= 1.0 + flutter * np.sin(TAU * r.uniform(38.0, 58.0) * np.arange(n) / SR + r.random() * TAU) * bell
    return fade(y, 0.004, 0.02)


def rustle(r):
    """Cloth: a couple of soft lumps of band noise, like a sleeve or a cloak catching up."""
    dur = r.uniform(0.28, 0.46)
    n = int(dur * SR)
    pos = np.arange(n) / n
    env = np.zeros(n)
    for _ in range(int(r.integers(2, 4))):
        env += r.uniform(0.5, 1.0) * np.exp(-((pos - r.uniform(0.15, 0.75)) / r.uniform(0.07, 0.16)) ** 2)
    rough = 0.55 + 0.45 * np.abs(lp(r.standard_normal(n), 180.0)) / 0.12
    y = bp(r.standard_normal(n), 700.0, 5200.0) * env * np.minimum(rough, 2.0)
    y += 0.4 * bp(r.standard_normal(n), 250.0, 700.0) * env
    return fade(y, 0.01, 0.03)


# ------------------------------------------------------------------ cuts and impacts

def rip(n, r, lo, hi, start=0.009, end=0.004):
    """Cloth parting: band noise chopped into grains that come faster and faster."""
    env = np.zeros(n)
    at = 0.0
    k = 0
    while at < n / SR:
        i = int(at * SR)
        env[i] = r.uniform(0.5, 1.0)
        gap = start + (end - start) * min(1.0, at / (n / SR))
        at += gap * r.uniform(0.7, 1.3)
        k += 1
    env = signal.lfilter([1.0], [1.0, -np.exp(-1.0 / (0.0028 * SR))], env)
    env *= decay(n, n / SR * 0.42) * np.minimum(1.0, np.arange(n) / (0.002 * SR))
    return bp(r.standard_normal(n), lo, hi) * env


def low_thud(n, r, f_from, f_to, tau):
    y = np.sin(glide(f_from, f_to, n, tau * 0.6)) * decay(n, tau)
    y += 0.7 * lp(r.standard_normal(n), 260.0) * decay(n, tau * 0.5)
    return y


def hit(r, kind):
    """A cut landing: cloth rips, the body takes it with a dry low thud. No wet layer on purpose."""
    if kind == "touch":
        n = int(r.uniform(0.17, 0.22) * SR)
        y = 1.0 * rip(n, r, 1500.0, 7500.0, 0.006, 0.004) * decay(n, 0.035)
        y += 0.45 * low_thud(n, r, r.uniform(150.0, 175.0), 95.0, 0.035)
        y += 0.4 * bp(r.standard_normal(n), 500.0, 1800.0) * decay(n, 0.012)        # the flat slap of cloth
    else:
        n = int(r.uniform(0.40, 0.48) * SR)
        y = 0.9 * rip(n, r, 1700.0, 8000.0)
        y += 1.0 * low_thud(n, r, r.uniform(118.0, 135.0), 58.0, 0.085)
        y += 0.45 * bp(r.standard_normal(n), 400.0, 1500.0) * decay(n, 0.02)
        # the blade leaving: a short falling hiss
        m = int(0.14 * SR)
        tail = svf_band(r.standard_normal(m), np.linspace(3400.0, 1100.0, m), 0.5) * np.hanning(m)
        put(y, tail, 0.05, 0.35)
    return trim(fade(np.tanh(y * 1.4), 0.0003, 0.02))


def heavy(r):
    """The heavy cut: a crack, a long rip, a big thud and a sub that drops away under it."""
    n = int(1.25 * SR)
    t = np.arange(n) / SR
    y = 1.3 * hp(r.standard_normal(n), 1200.0) * decay(n, 0.007)                    # the crack
    long_rip = np.zeros(n)
    m = int(0.32 * SR)
    long_rip[:m] = rip(m, r, 1400.0, 8000.0, 0.010, 0.0035)
    y += 1.3 * long_rip
    y += 1.0 * low_thud(n, r, r.uniform(120.0, 135.0), 55.0, 0.13)
    sub = np.sin(glide(r.uniform(72.0, 80.0), 31.0, n, 0.28)) * np.minimum(1.0, t / 0.015) * decay(n, 0.34)
    y += 0.55 * sub
    y += 0.7 * bp(r.standard_normal(n), 200.0, 1400.0) * decay(n, 0.06)
    y = np.tanh(y * 1.5)
    return trim(fade(reverb(y, 0.10, 0.8, 2, 2500.0), 0.0003, 0.05))


def glass(r):
    """The picture breaking: one sharp crack, then a rain of tiny bright chimes thinning out."""
    n = int(1.15 * SR)
    y = np.zeros((n, 2))
    crack = hp(r.standard_normal(n), 1800.0) * decay(n, 0.005) + 0.5 * bp(r.standard_normal(n), 900.0, 4000.0) * decay(n, 0.02)
    y += pan(crack, 0.0)
    count = int(r.integers(110, 150))
    for _ in range(count):
        at = 0.004 + r.exponential(0.16)
        if at > 0.95:
            continue
        m = int(r.uniform(0.03, 0.16) * SR)
        f = r.uniform(2200.0, 9500.0)
        t = np.arange(m) / SR
        shard = np.sin(TAU * f * t) + 0.5 * np.sin(TAU * f * r.uniform(1.4, 2.6) * t + 1.0)
        shard *= decay(m, r.uniform(0.008, 0.04)) * r.uniform(0.15, 0.7) * np.exp(-at * 2.2)
        i = int(at * SR)
        k = min(m, n - i)
        y[i:i + k] += pan(shard[:k], r.uniform(-0.8, 0.8))
    wash = hp(r.standard_normal(n), 5000.0) * decay(n, 0.12) * 0.12
    y += pan(wash, 0.0)
    return trim(fade(reverb(y, 0.12, 0.7, 1, 9000.0), 0.0003, 0.04))


# ------------------------------------------------------------------ feet

def step(r):
    """A soft-soled foot on stone tile: a low heel knock, the slap of the sole, a few grains of grit."""
    n = int(0.2 * SR)
    y = bp(r.standard_normal(n), 85.0, 380.0) * decay(n, r.uniform(0.014, 0.022))
    y += 0.5 * np.sin(glide(r.uniform(150.0, 190.0), 110.0, n, 0.01)) * decay(n, 0.018)
    slap = bp(r.standard_normal(n), 650.0, 2600.0) * decay(n, r.uniform(0.008, 0.014)) * 0.5
    put(y, slap, r.uniform(0.0, 0.006))
    toe = bp(r.standard_normal(n), 120.0, 900.0) * decay(n, 0.012) * r.uniform(0.25, 0.45)
    put(y, toe, r.uniform(0.045, 0.075))
    for _ in range(int(r.integers(3, 7))):
        m = int(r.uniform(0.002, 0.006) * SR)
        g = bp(r.standard_normal(m + 200), 2500.0, 7000.0)[100:100 + m] * np.hanning(m)
        put(y, g, r.uniform(0.004, 0.09), r.uniform(0.08, 0.22))
    return trim(fade(y, 0.0003, 0.02))


# ------------------------------------------------------------------ drums, wood, bell

def taiko(r, f0=70.0, dur=1.7, hard=1.0):
    """A big skin drum: the stick, a head whose pitch sags as it rings, and a few head modes."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    bend = 1.0 + 0.45 * hard * np.exp(-t / 0.03)
    y = np.zeros(n)
    for ratio, amp, tau in ((1.0, 1.0, 0.5), (1.59, 0.5, 0.26), (2.14, 0.3, 0.18), (2.30, 0.2, 0.14), (2.65, 0.12, 0.1)):
        y += amp * np.sin(TAU * np.cumsum(f0 * ratio * bend) / SR) * np.exp(-t / tau)
    y += 0.7 * hard * lp(r.standard_normal(n), 1800.0) * decay(n, 0.006)
    y += 0.4 * bp(r.standard_normal(n), 60.0, 220.0) * decay(n, 0.08)
    return np.tanh(y * 1.1)


def clack(r, base=1150.0):
    """Two blocks of hard wood struck together."""
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for ratio, amp, tau in ((1.0, 1.0, 0.014), (2.36, 0.7, 0.009), (3.9, 0.4, 0.006), (5.3, 0.25, 0.004)):
        y += amp * np.sin(TAU * base * ratio * (1.0 + r.normal(0, 0.01)) * t) * np.exp(-t / tau)
    y += 0.6 * hp(r.standard_normal(n), 2000.0) * decay(n, 0.002)
    return y


def bell(r, f0=104.0, dur=9.0):
    """A big temple bell, a long way off: low partials that beat slowly, a soft strike, air in between."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for ratio, amp, tau in ((1.0, 1.0, 5.5), (2.0, 0.7, 4.0), (2.52, 0.45, 2.8), (3.02, 0.5, 2.2), (4.12, 0.3, 1.5),
                            (5.3, 0.2, 1.0), (6.6, 0.12, 0.7)):
        f = f0 * ratio
        beat = r.uniform(0.3, 1.3)
        y += amp * np.exp(-t / tau) * (np.sin(TAU * f * t + r.random() * TAU) + 0.7 * np.sin(TAU * (f + beat) * t + r.random() * TAU))
    y += 2.0 * lp(r.standard_normal(n), 500.0) * decay(n, 0.03)
    y *= np.minimum(1.0, t / 0.012)
    y = lp(y, 1500.0)                                    # distance takes the top off
    return y


# ------------------------------------------------------------------ the sets

def variants(count, seed, make):
    return [make(np.random.default_rng(seed + i * 101)) for i in range(count)]


def level_group(xs, peak_db):
    """Brings the variants of one event to the same loudness, then the loudest peak to `peak_db`."""
    xs = [x / max(np.max(np.abs(x)), 1e-9) for x in xs]
    rms = [np.sqrt(np.mean(x ** 2)) for x in xs]
    target = np.median(rms)
    xs = [x * np.clip(target / q, 0.6, 1.6) for x, q in zip(xs, rms)]
    top = max(np.max(np.abs(x)) for x in xs)
    return [x * db(peak_db) / top for x in xs]


def make_ui():
    out = {}
    r = np.random.default_rng(900)
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    tick = (np.sin(TAU * 1700.0 * t) + 0.5 * np.sin(TAU * 2750.0 * t)) * np.exp(-t / 0.007) + 0.4 * clack(r, 1500.0)[:n]
    out["ui_tick"] = [norm(fade(tick, 0.0003, 0.01), -10.0)]
    conf = np.zeros(int(0.9 * SR))
    put(conf, pluck(note(D5), 0.8, r, 0.8, 0.7), 0.0)
    put(conf, pluck(note(A5), 0.7, r, 0.7, 0.7), 0.085, 0.8)
    out["ui_confirm"] = [norm(trim(fade(reverb(conf, 0.12, 0.6), 0.0003, 0.05)), -9.0)]
    back = np.zeros(int(0.6 * SR))
    put(back, pluck(note(A4), 0.5, r, 0.45, 0.4), 0.0)
    put(back, pluck(note(D4), 0.5, r, 0.45, 0.4), 0.07, 0.8)
    out["ui_pause"] = [norm(trim(fade(back, 0.0003, 0.05)), -10.0)]
    return out


def make_round():
    out = {}
    r = np.random.default_rng(1000)
    # the call to the round: two clacks of wood, the second a touch higher
    intro = np.zeros(int(1.0 * SR))
    put(intro, clack(r, 1100.0), 0.0, 0.8)
    put(intro, clack(r, 1180.0), 0.42, 1.0)
    intro = reverb(intro, 0.22, 0.9, 1)
    out["round_intro"] = [norm(trim(fade(np.stack([intro, reverb(intro, 0.1, 0.5, 3)[:len(intro)]], axis=1), 0.0003, 0.05)), -6.0)]
    # begin: one drum stroke with a clack on top of it
    begin = np.zeros(int(2.0 * SR))
    put(begin, taiko(r, 78.0, 1.9), 0.0)
    put(begin, clack(r, 1250.0), 0.0, 0.8)
    left = reverb(begin, 0.22, 1.3, 0, 3000.0)
    right = reverb(begin, 0.22, 1.3, 2, 3000.0)
    out["round_start"] = [norm(trim(fade(np.stack([left, right], axis=1), 0.0003, 0.08)), -1.5)]
    # play resumes after a wound: one clack
    one = reverb(clack(r, 1150.0), 0.2, 0.7, 1)
    out["round_resume"] = [norm(trim(fade(pan(one, 0.0), 0.0003, 0.04)), -9.0)]
    return out


def phrase(length, notes, r, t60=2.6, bright=0.6):
    """notes: (time s, midi, gain, pan). Returns stereo."""
    y = np.zeros((int(length * SR), 2))
    for at, m, gain, where in notes:
        s = pluck(note(m), min(4.5, length - at), r, t60, bright)
        i = int(at * SR)
        k = min(len(s), len(y) - i)
        y[i:i + k] += pan(s[:k], where) * gain
    return y


def pad(freqs, dur, r, attack=0.6, release=1.5):
    """A held, breathing tone: a few detuned voices per pitch with soft harmonics."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros((n, 2))
    for f in freqs:
        for v in range(3):
            fv = f * (1.0 + (v - 1) * 0.0035)
            s = np.zeros(n)
            for k in range(1, 6):
                s += np.sin(TAU * fv * k * t + r.random() * TAU) / k ** 1.8
            s *= 1.0 + 0.15 * np.sin(TAU * r.uniform(0.15, 0.4) * t + r.random() * TAU)
            y += pan(s, (v - 1) * 0.6)
    env = np.minimum(1.0, t / attack) * np.minimum(1.0, (dur - t) / release)
    return y * env[:, None]


def make_stingers():
    out = {}
    r = np.random.default_rng(1100)
    # round won: three notes climbing to the fifth, a soft drum under the last
    y = phrase(2.6, [(0.0, D4, 0.8, -0.2), (0.22, A4, 0.9, 0.1), (0.50, D5, 1.0, 0.0)], r)
    put(y[:, 0], taiko(r, 82.0, 1.4, 0.6), 0.50, 0.5)
    put(y[:, 1], taiko(r, 82.0, 1.4, 0.6), 0.50, 0.5)
    out["sting_round_won"] = [norm(trim(fade(reverb(y, 0.18, 1.1), 0.0003, 0.1)), -4.0)]
    # round lost: two notes falling a semitone onto the low D, dull
    y = phrase(2.8, [(0.0, BB4, 0.9, 0.1), (0.30, A4, 0.8, -0.1), (0.75, EB4, 0.9, 0.0), (0.75, D3, 0.8, 0.0)], r, 2.0, 0.35)
    put(y[:, 0], taiko(r, 60.0, 1.6, 0.5), 0.75, 0.55)
    put(y[:, 1], taiko(r, 60.0, 1.6, 0.5), 0.75, 0.55)
    out["sting_round_lost"] = [norm(trim(fade(reverb(y, 0.18, 1.2, 0, 3000.0), 0.0003, 0.1)), -4.0)]
    # victory: a rising five-note line that lands on the high D over a held D and A, two drum strokes
    y = phrase(6.0, [(0.0, D4, 0.8, -0.3), (0.28, G4, 0.8, -0.1), (0.56, A4, 0.9, 0.1), (0.98, BB4, 0.8, 0.2),
                     (1.40, D5, 1.0, 0.0), (2.30, A4, 0.6, -0.2), (2.62, D5, 0.8, 0.2), (2.62, D4, 0.6, -0.2)], r, 3.0, 0.7)
    for at, f0, g in ((0.0, 74.0, 0.6), (1.40, 66.0, 0.8)):
        d = taiko(r, f0, 1.8, 0.8)
        put(y[:, 0], d, at, g)
        put(y[:, 1], d, at, g)
    held = pad([note(D3), note(A3), note(D4)], 4.6, r, 1.2, 2.2) * 0.05
    y[int(1.2 * SR):int(1.2 * SR) + len(held)] += held[:len(y) - int(1.2 * SR)]
    out["sting_victory"] = [norm(trim(fade(reverb(y, 0.2, 1.5), 0.0003, 0.3)), -3.0)]
    # defeat: four slow notes down the scale, then the low D alone with a dark held tone
    y = phrase(6.5, [(0.0, BB4, 0.9, 0.2), (0.62, A4, 0.8, 0.0), (1.30, G4, 0.8, -0.1), (2.10, EB4, 0.9, 0.1),
                     (3.10, D3, 1.0, 0.0)], r, 2.4, 0.3)
    d = taiko(r, 56.0, 2.2, 0.5)
    put(y[:, 0], d, 3.10, 0.7)
    put(y[:, 1], d, 3.10, 0.7)
    held = pad([note(D3) / 2.0, note(EB4) / 2.0], 4.2, r, 1.5, 2.2) * 0.07
    y[int(2.1 * SR):int(2.1 * SR) + len(held)] += held[:len(y) - int(2.1 * SR)]
    out["sting_defeat"] = [norm(trim(fade(reverb(lp(y, 5000.0), 0.22, 1.8, 0, 2500.0), 0.0003, 0.3)), -3.0)]
    return out


def make_ambience():
    """Rooftop at dusk, 48 s, stereo, seamless: wind with gusts, the town far below, insects."""
    length = 48.0
    n = int(length * SR)
    r = np.random.default_rng(1200)
    y = np.zeros((n, 2))
    gust = 0.25 + 0.75 * pwobble(n, r, 1, 14, 1.6)                  # the same gusts reach both ears
    for c in range(2):
        own = 0.75 + 0.25 * pwobble(n, r, 3, 30)
        body = pnoise(n, r, band_shape(70.0, 520.0, 2.0, -0.5))
        hiss = pnoise(n, r, band_shape(600.0, 2600.0, 2.0, -0.4))
        y[:, c] += body * gust * own * 0.9 + hiss * gust ** 2.4 * own * 0.45
    # the wind finds an edge of the roof and whistles, only in the stronger gusts
    for centre, where in ((705.0, -0.5), (812.0, 0.55), (1130.0, 0.1)):
        tone = pnoise(n, r, band_shape(centre * 0.97, centre * 1.03, 6.0))
        y += pan(tone * np.clip(gust - 0.55, 0.0, 1.0) ** 2 * pwobble(n, r, 5, 40, 2.0) * 0.9, where)
    # the town: many voices and doings, too far to make out, coming and going
    town = np.zeros(n)
    for centre in np.geomspace(240.0, 1350.0, 11):
        voice = pnoise(n, r, band_shape(centre * 0.88, centre * 1.12, 4.0))
        syll = pwobble(n, r, int(2.0 * length), int(5.5 * length), 2.0)       # 2 to 5.5 Hz: the rate of speech
        town += voice * syll * pwobble(n, r, 1, 9) / (centre / 240.0) ** 0.6
    town = town / np.max(np.abs(town)) * (0.6 + 0.4 * pwobble(n, r, 1, 5))
    y += pan(town, -0.15) * 0.16 + pan(np.roll(town, int(0.013 * SR)), 0.35) * 0.10
    # a low hum under everything: the valley
    y += pan(pnoise(n, r, band_shape(35.0, 95.0, 3.0)), 0.0) * 0.12
    # crickets: each sings in bouts, three or four short pulses to a chirp
    for k in range(6):
        f = r.uniform(3900.0, 5300.0)
        where = r.uniform(-0.9, 0.9)
        loud = r.uniform(0.012, 0.03)
        every = r.uniform(0.42, 0.66)
        pulses = int(r.integers(3, 5))
        active = pwobble(n, r, 1, 6) > r.uniform(0.35, 0.6)
        m = int(0.011 * SR)
        one = np.sin(TAU * f * np.arange(m) / SR) * np.hanning(m)
        chirp = np.zeros(int(0.017 * SR) * pulses)
        for p in range(pulses):
            put(chirp, one, p * 0.017, 0.6 + 0.4 * p / pulses)
        mono = np.zeros(n)
        at = r.uniform(0.0, every)
        while at < length:
            if active[int(at * SR) % n]:
                put_wrap(mono, chirp, at, r.uniform(0.7, 1.0))
            at += every * r.uniform(0.96, 1.04)
        y += pan(mono, where) * loud
    # one long thin trill further off
    trill_f = round(6400.0 * length) / length
    trill = np.sin(TAU * trill_f * np.arange(n) / SR) * (0.5 + 0.5 * np.sin(TAU * round(46.0 * length) / length * np.arange(n) / SR)) ** 2
    y += pan(trill * (0.3 + 0.7 * pwobble(n, r, 1, 4)), 0.6) * 0.006
    y = reverb_loop(y, 0.06, 1.2, 1, 3500.0)
    return {"loop_ambience": [norm(y, -8.0)]}


def make_fire():
    """A burning hem, 6 s, mono, seamless: a fluttering low roar, a hiss, crackles and a few pops."""
    length = 6.0
    n = int(length * SR)
    r = np.random.default_rng(1300)
    flutter = 0.45 + 0.55 * pwobble(n, r, int(2 * length), int(11 * length), 1.3)
    y = pnoise(n, r, band_shape(60.0, 300.0, 2.0, -0.5)) * flutter * 0.55
    y += pnoise(n, r, band_shape(1800.0, 6500.0, 2.0)) * flutter ** 2 * 0.10
    at = 0.0
    while at < length:
        at += r.exponential(1.0 / 16.0) * (0.3 if r.random() < 0.3 else 1.0)      # crackles come in little runs
        m = int(r.uniform(0.004, 0.03) * SR)
        centre = r.uniform(1400.0, 5200.0)
        c = bp(r.standard_normal(m + 300), centre * 0.7, min(centre * 1.5, 12000.0))[300:] * decay(m, r.uniform(0.0012, 0.008))
        amp = min(1.0, r.lognormal(-1.6, 0.7))
        put_wrap(y, c, at, amp)
        if amp > 0.5:
            pop = np.sin(glide(240.0, 120.0, int(0.03 * SR), 0.01)) * decay(int(0.03 * SR), 0.008)
            put_wrap(y, pop, at, amp * 0.5)
    return {"loop_fire": [norm(y, -7.0)]}


def make_music():
    """The bed: 64 s, stereo, seamless. A low D and its fifth breathing, breath noise far back, and
    four short plucked phrases on D Eb G A Bb with long gaps between them. Leaves the middle of the
    spectrum to the fight."""
    length = 64.0
    n = int(length * SR)
    r = np.random.default_rng(1400)
    t = np.arange(n) / SR
    y = np.zeros((n, 2))

    def snap(f):
        return round(f * length) / length       # a whole number of cycles in the loop

    # the drone: D2, A2, D3, each a few detuned voices that swell on their own slow periods
    for f, amp in ((note(D3) / 2.0, 1.0), (note(A3) / 2.0, 0.45), (note(D3), 0.35), (note(A3), 0.10)):
        for v in range(3):
            fv = snap(f * (1.0 + (v - 1) * 0.004))
            s = np.zeros(n)
            for k in range(1, 5):
                s += np.sin(TAU * snap(fv * k) * t + r.random() * TAU) / k ** 2.0
            swell = 0.55 + 0.45 * np.sin(TAU * (int(r.integers(1, 5)) / length) * t + r.random() * TAU)
            y += pan(s * swell * amp, (v - 1) * 0.5)
    y *= 0.11
    # breath: air through a pipe, far back, rising twice in the loop
    for centre, where in ((snap(note(A4)), -0.4), (snap(note(D5)), 0.4)):
        air = pnoise(n, r, band_shape(centre * 0.94, centre * 1.06, 5.0))
        rise = np.clip(np.sin(TAU * (2.0 / length) * t + (1.0 if where > 0 else 2.6)), 0.0, 1.0) ** 2
        y += pan(air * rise * pwobble(n, r, 8, 40), where) * 0.035
    # the motif: our own, four phrases with silence between (time s, note, gain, pan)
    motif = [
        (5.0, A4, 0.80, -0.25), (5.9, BB4, 0.90, -0.10), (7.0, A4, 0.55, 0.05), (9.2, D4, 0.80, 0.20),
        (20.0, D4, 0.70, 0.25), (21.2, G4, 0.80, 0.10), (22.9, A4, 0.90, -0.10), (26.2, D5, 0.55, -0.30),
        (36.0, BB4, 0.80, 0.15), (36.8, A4, 0.75, 0.05), (38.3, G4, 0.75, -0.10), (40.4, EB4, 0.85, -0.20), (43.4, D4, 0.80, 0.0),
        (52.5, D3, 0.90, 0.0), (54.2, A3, 0.75, 0.2), (56.9, D4, 0.70, -0.2), (57.3, A4, 0.40, 0.3),
    ]
    plucked = np.zeros((n, 2))
    for at, m, gain, where in motif:
        s = pluck(note(m), 5.0, r, 3.2, 0.5)
        st = pan(s, where) * gain
        idx = (int(at * SR) + np.arange(len(s))) % n
        np.add.at(plucked, idx, st)
    y += plucked * 0.30
    # a drum a long way off, twice
    for at in (0.5, 32.5):
        d = lp(taiko(r, 58.0, 2.4, 0.4), 400.0)
        idx = (int(at * SR) + np.arange(len(d))) % n
        np.add.at(y, idx, pan(d, 0.0) * 0.22)
    y = reverb_loop(y, 0.25, 2.0, 0, 3500.0)
    return {"loop_music": [norm(y, -8.0)]}


def make_far():
    out = {}
    # the same bell struck twice, a little differently
    bells = []
    for i in range(2):
        r = np.random.default_rng(1500 + i)
        b = bell(np.random.default_rng(1500), 104.0, 9.0) * (1.0 if i == 0 else 0.9)
        b += 0.3 * lp(r.standard_normal(len(b)), 300.0) * decay(len(b), 0.04)
        left = reverb(b, 0.45, 2.6, 0, 1800.0)
        right = reverb(b, 0.45, 2.6, 2, 1800.0)
        st = np.stack([left * 0.8, right], axis=1)                 # from the gate, to the right
        bells.append(trim(fade(st, 0.02, 1.0), -50.0))
    out["far_bell"] = [norm(b, -12.0) for b in bells]
    # something wooden knocked, down in the town
    knocks = []
    for i in range(3):
        r = np.random.default_rng(1600 + i)
        k = np.zeros(int(0.5 * SR))
        put(k, clack(r, r.uniform(420.0, 560.0)), 0.0)
        if i > 0:
            put(k, clack(r, r.uniform(420.0, 560.0)), r.uniform(0.16, 0.26), 0.7)
        k = lp(reverb(k, 0.5, 1.2, i, 1500.0), 1400.0)
        knocks.append(trim(fade(pan(k, r.uniform(-0.6, 0.2)), 0.002, 0.2), -50.0))
    out["far_knock"] = [norm(k, -16.0) for k in knocks]
    return out


def build(only):
    groups = {}          # name -> list of arrays
    loops = set()

    def want(name):
        return not only or any(name.startswith(p) or p.startswith(name) for p in only)

    def add(name, xs, peak_db=None):
        if peak_db is not None:
            xs = level_group(xs, peak_db)
        groups[name] = xs

    if want("whoosh"):
        add("whoosh_light", variants(5, 100, lambda r: whoosh(r, "light")), -8.0)
        add("whoosh_medium", variants(5, 200, lambda r: whoosh(r, "medium")), -6.0)
        add("whoosh_heavy", variants(4, 300, lambda r: whoosh(r, "heavy")), -4.0)
    if want("clash"):
        add("clash", variants(7, 400, lambda r: clash(r, "clash")), -1.5)
        add("clash_parry", variants(4, 500, lambda r: clash(r, "parry")), -1.5)
        add("clash_heavy", variants(3, 600, lambda r: clash(r, "heavy")), -1.0)
    if want("scrape"):
        add("scrape", variants(4, 700, scrape), -5.0)
    if want("hit"):
        add("hit_touch", variants(4, 800, lambda r: hit(r, "touch")), -6.0)
        add("hit_cut", variants(5, 820, lambda r: hit(r, "cut")), -2.5)
        add("hit_heavy", variants(3, 840, heavy), -1.0)
    if want("glass"):
        add("glass", variants(3, 860, glass), -3.0)
    if want("step"):
        add("step", variants(7, 880, step), -9.0)
    if want("cloth"):
        add("cloth", variants(5, 890, rustle), -12.0)
    if want("ui"):
        groups.update(make_ui())
    if want("round"):
        groups.update(make_round())
    if want("sting"):
        groups.update(make_stingers())
    if want("far"):
        groups.update(make_far())
    if want("loop_fire"):
        groups.update(make_fire())
        loops.add("loop_fire")
    if want("loop_ambience"):
        groups.update(make_ambience())
        loops.add("loop_ambience")
    if want("loop_music"):
        groups.update(make_music())
        loops.add("loop_music")
    return groups, loops


def write_wav(path, x, loop):
    x = np.asarray(x, dtype=float)
    x = x - np.mean(x, axis=0)                           # no DC
    channels = 1 if x.ndim == 1 else x.shape[1]
    # dither, so quiet tails and loops do not turn to grit at 16 bits
    r = np.random.default_rng(zlib.crc32(os.path.basename(path).encode()))
    x = x + (r.random(x.shape) - r.random(x.shape)) / 32768.0
    pcm = np.clip(np.round(x * 32767.0), -32767, 32767).astype("<i2")
    if not loop:
        pcm[-1] = 0
    data = pcm.tobytes()
    chunks = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, channels, SR, SR * channels * 2, channels * 2, 16)
    chunks += struct.pack("<4sI", b"data", len(data)) + data
    if loop:
        chunks += struct.pack("<4sI9I", b"smpl", 60, 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
        chunks += struct.pack("<6I", 0, 0, 0, len(pcm) - 1, 0, 0)
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def main():
    only = [a for a in sys.argv[1:] if not a.startswith("-")]
    os.makedirs(OUT, exist_ok=True)
    groups, loops = build(only)
    manifest_path = os.path.join(OUT, "manifest.json")
    manifest = {}
    if only and os.path.exists(manifest_path):
        with open(manifest_path) as f:
            manifest = json.load(f)
    for name in sorted(groups):
        files = []
        for i, x in enumerate(groups[name]):
            single = len(groups[name]) == 1
            fname = "%s.wav" % name if single else "%s_%02d.wav" % (name, i + 1)
            write_wav(os.path.join(OUT, fname), x, name in loops)
            files.append({"file": fname, "seconds": round(len(x) / SR, 3), "channels": 1 if x.ndim == 1 else 2})
        manifest[name] = {"loop": name in loops, "files": files}
        print("%-18s %d file(s)  %s s" % (name, len(files), ", ".join("%.2f" % f["seconds"] for f in files)))
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
    print("wrote %d groups to %s" % (len(groups), OUT))


if __name__ == "__main__":
    main()
