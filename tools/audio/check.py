"""Checks every WAV in assets/audio/ without ears.

    python tools/audio/check.py [--verbose]        exit 0 = every file passed

Per file: format (44.1 kHz, 16 bit), duration, peak, RMS, a LUFS-like loudness (K-weighted, gated),
DC offset, clipped samples, spectral centroid, onset time (how long until the sound reaches a tenth
of its peak: an impact must start on its frame), how quiet the last sample is, and for loops the
seam (the jump from the last sample to the first against the largest jump inside the file, the level
either side of the seam, and the `smpl` loop chunk). Per event: the loudness spread of its variants.
The bounds are per family (file name prefix) and are listed in RULES below.
"""
import os
import struct
import sys

import numpy as np
from scipy import signal

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DIR = os.path.join(ROOT, "assets", "audio")

# Peak ranges are wide at the bottom on purpose: variants are matched by loudness, so their peaks differ.
# prefix: seconds (lo, hi), peak dBFS (lo, hi), centroid Hz (lo, hi), onset ms max (None = not an impact),
#         minimum number of variants
RULES = [
    ("whoosh_light",     (0.15, 0.35), (-12.0, -5.0), (1200, 6000), None, 4),
    ("whoosh_medium",    (0.25, 0.45), (-10.0, -3.0),  (800, 4500),  None, 4),
    ("whoosh_heavy",     (0.40, 0.70), (-8.0, -2.0),  (300, 3000),  None, 4),
    ("clash_parry",      (0.8, 2.6),   (-6.0, -0.5),  (2500, 9000), 3.0, 3),
    ("clash_heavy",      (0.6, 2.2),   (-6.0, -0.5),  (700, 7000),  3.0, 3),
    ("clash",            (0.4, 1.6),   (-6.0, -0.5),  (1800, 9000), 3.0, 6),
    ("scrape",           (0.3, 1.2),   (-9.0, -3.0),  (2500, 9000), 20.0, 3),
    ("hit_touch",        (0.10, 0.30), (-8.0, -4.0),  (500, 5000),  3.0, 4),
    ("hit_cut",          (0.25, 0.60), (-4.5, -1.0),  (300, 4500),  3.0, 4),
    ("hit_heavy",        (0.8, 2.4),   (-3.0, -0.5),  (60, 2500),   3.0, 3),
    ("glass",            (0.6, 2.2),   (-5.0, -1.5),  (3000, 11000), 3.0, 3),
    ("step",             (0.08, 0.25), (-13.0, -7.0), (250, 3500),  4.0, 6),
    ("cloth",            (0.2, 0.6),   (-16.0, -10.0), (800, 4500), None, 4),
    ("ui_",              (0.05, 1.6),  (-12.0, -7.0), (400, 5000),  5.0, 1),
    ("round_start",      (1.2, 3.6),   (-3.0, -0.5),  (60, 1500),   5.0, 1),
    ("round_",           (0.1, 2.2),   (-11.0, -4.0), (800, 6000),  5.0, 1),
    ("sting_",           (2.0, 9.0),   (-5.0, -2.0),  (100, 2500),  8.0, 1),
    ("far_bell",         (5.0, 14.0),  (-14.0, -10.0), (80, 900),   None, 2),
    ("far_knock",        (0.3, 2.5),   (-18.0, -14.0), (250, 1500), None, 2),
    ("loop_fire",        (4.0, 12.0),  (-9.0, -5.0),  (200, 5000),  None, 1),
    ("loop_ambience",    (30.0, 90.0), (-10.0, -6.0), (80, 1500),   None, 1),
    ("loop_music",       (40.0, 120.0), (-10.0, -6.0), (60, 1200),  None, 1),
]
SPREAD_DB = 4.0        # variants of one event: loudest to quietest, LUFS-like
MAX_DC = 0.002
TAIL_DB = -45.0        # a one-shot must end quieter than this against its own peak


def read_wav(path):
    with open(path, "rb") as f:
        raw = f.read()
    if raw[:4] != b"RIFF" or raw[8:12] != b"WAVE":
        raise ValueError("not a RIFF WAVE file")
    at = 12
    fmt = None
    data = None
    loop = None
    while at + 8 <= len(raw):
        tag, size = struct.unpack("<4sI", raw[at:at + 8])
        body = raw[at + 8:at + 8 + size]
        if tag == b"fmt ":
            fmt = struct.unpack("<HHIIHH", body[:16])
        elif tag == b"data":
            data = body
        elif tag == b"smpl":
            loops = struct.unpack("<I", body[28:32])[0]
            if loops > 0:
                loop = struct.unpack("<II", body[44:52])
        at += 8 + size + (size & 1)
    kind, channels, rate, _, _, bits = fmt
    x = np.frombuffer(data, dtype="<i2").astype(float) / 32768.0
    x = x.reshape(-1, channels)
    return x, rate, bits, kind, loop


def k_weight(x, fs):
    """BS.1770 K-weighting: a high shelf (+4 dB above about 1.7 kHz) and a 38 Hz high-pass."""
    g, q, fc = 3.99984385397, 0.7071752369554193, 1681.9744509555319
    a = 10.0 ** (g / 40.0)
    w = 2.0 * np.pi * fc / fs
    al = np.sin(w) / (2.0 * q)
    b = [a * ((a + 1) + (a - 1) * np.cos(w) + 2 * np.sqrt(a) * al), -2 * a * ((a - 1) + (a + 1) * np.cos(w)),
         a * ((a + 1) + (a - 1) * np.cos(w) - 2 * np.sqrt(a) * al)]
    d = [(a + 1) - (a - 1) * np.cos(w) + 2 * np.sqrt(a) * al, 2 * ((a - 1) - (a + 1) * np.cos(w)),
         (a + 1) - (a - 1) * np.cos(w) - 2 * np.sqrt(a) * al]
    x = signal.lfilter(np.array(b) / d[0], np.array(d) / d[0], x, axis=0)
    q, fc = 0.5003270373253953, 38.13547087613982
    w = 2.0 * np.pi * fc / fs
    al = np.sin(w) / (2.0 * q)
    b = [(1 + np.cos(w)) / 2, -(1 + np.cos(w)), (1 + np.cos(w)) / 2]
    d = [1 + al, -2 * np.cos(w), 1 - al]
    return signal.lfilter(np.array(b) / d[0], np.array(d) / d[0], x, axis=0)


def loudness(x, fs):
    """LUFS-like: K-weighted, 400 ms blocks, gated at -70 absolute and -10 relative. A sound shorter
    than a block is measured over its loudest 100 ms windows instead, so short hits compare fairly."""
    y = k_weight(x, fs)
    block = int(0.4 * fs)
    if len(y) < block * 2:
        block = max(1, min(len(y), int(0.1 * fs)))
    hop = max(1, block // 4)
    powers = []
    for i in range(0, max(1, len(y) - block + 1), hop):
        powers.append(np.sum(np.mean(y[i:i + block] ** 2, axis=0)))
    powers = np.array(powers)
    lufs = -0.691 + 10.0 * np.log10(np.maximum(powers, 1e-12))
    keep = powers[lufs > -70.0]
    if len(keep) == 0:
        return -99.0
    rel = -0.691 + 10.0 * np.log10(np.mean(keep)) - 10.0
    keep = keep[-0.691 + 10.0 * np.log10(keep) > rel]
    return -0.691 + 10.0 * np.log10(np.mean(keep))


def dbfs(v):
    return 20.0 * np.log10(max(v, 1e-9))


def analyse(path):
    x, rate, bits, kind, loop = read_wav(path)
    mono = x.mean(axis=1)
    peak = np.max(np.abs(x))
    spec = np.abs(np.fft.rfft(mono * np.hanning(len(mono)))) ** 2
    freqs = np.fft.rfftfreq(len(mono), 1.0 / rate)
    env = np.max(np.abs(x), axis=1)
    first = np.nonzero(env >= 0.1 * peak)[0]
    out = {
        "rate": rate, "bits": bits, "pcm": kind == 1, "channels": x.shape[1], "seconds": len(x) / rate,
        "peak": dbfs(peak), "rms": dbfs(np.sqrt(np.mean(x ** 2))), "lufs": loudness(x, rate),
        "dc": float(np.max(np.abs(x.mean(axis=0)))),
        "clipped": int(np.sum(np.abs(x) >= 32767.0 / 32768.0)),
        "centroid": float(np.sum(freqs * spec) / max(np.sum(spec), 1e-20)),
        "onset_ms": 1000.0 * first[0] / rate if len(first) else 0.0,
        "tail": dbfs(np.max(np.abs(x[-1]))) - dbfs(peak),
        "loop": loop, "frames": len(x),
    }
    # the seam: last sample to first, against the largest sample-to-sample jump anywhere in the file
    jumps = np.max(np.abs(np.diff(x, axis=0)), axis=1)
    out["seam"] = float(np.max(np.abs(x[0] - x[-1])) / max(np.percentile(jumps, 99.9), 1e-9))
    w = int(0.25 * rate)
    if len(x) > 4 * w:
        out["seam_level"] = abs(dbfs(np.sqrt(np.mean(x[:w] ** 2))) - dbfs(np.sqrt(np.mean(x[-w:] ** 2))))
    else:
        out["seam_level"] = 0.0
    return out


def rule_for(name):
    for rule in RULES:
        if name.startswith(rule[0]):
            return rule
    return None


def group_of(name):
    stem = name[:-4]
    parts = stem.rsplit("_", 1)
    return parts[0] if len(parts) == 2 and parts[1].isdigit() else stem


def main():
    verbose = "--verbose" in sys.argv
    files = sorted(f for f in os.listdir(DIR) if f.endswith(".wav"))
    if not files:
        print("FAIL  no WAV files in", DIR)
        return 1
    print("%-22s %5s %2s %6s %6s %6s %7s %6s %7s %5s  %s" % ("file", "sec", "ch", "peak", "rms", "LUFS~", "centr", "onset", "dc", "clip", "result"))
    fails = 0
    groups = {}
    for name in files:
        try:
            a = analyse(os.path.join(DIR, name))
        except Exception as e:      # a broken file is a failure, not a crash
            print("%-22s FAIL  unreadable: %s" % (name, e))
            fails += 1
            continue
        rule = rule_for(name)
        why = []
        if a["rate"] != 44100 or a["bits"] != 16 or not a["pcm"]:
            why.append("format %d Hz %d bit" % (a["rate"], a["bits"]))
        if a["clipped"] > 0:
            why.append("%d clipped samples" % a["clipped"])
        if a["dc"] > MAX_DC:
            why.append("DC %.4f" % a["dc"])
        is_loop = name.startswith("loop_")
        if rule is None:
            why.append("no rule for this name")
        else:
            _, dur, peak, centroid, onset, _ = rule
            if not dur[0] <= a["seconds"] <= dur[1]:
                why.append("length %.2f not in %s" % (a["seconds"], dur))
            if not peak[0] <= a["peak"] <= peak[1]:
                why.append("peak %.1f not in %s" % (a["peak"], peak))
            if not centroid[0] <= a["centroid"] <= centroid[1]:
                why.append("centroid %.0f not in %s" % (a["centroid"], centroid))
            if onset is not None and a["onset_ms"] > onset:
                why.append("onset %.1f ms > %.1f" % (a["onset_ms"], onset))
        if is_loop:
            if a["loop"] is None:
                why.append("no smpl loop chunk")
            elif a["loop"] != (0, a["frames"] - 1):
                why.append("loop points %s, file has %d frames" % (a["loop"], a["frames"]))
            if a["seam"] > 1.0:
                why.append("seam jump %.2f x the largest step inside" % a["seam"])
            if a["seam_level"] > 3.0:
                why.append("level differs %.1f dB across the seam" % a["seam_level"])
        else:
            if a["tail"] > TAIL_DB:
                why.append("ends at %.0f dB under its peak (click)" % a["tail"])
        groups.setdefault(group_of(name), []).append(a["lufs"])
        ok = not why
        fails += 0 if ok else 1
        extra = ""
        if is_loop:
            extra = "  seam=%.2f level=%.1fdB" % (a["seam"], a["seam_level"])
        print("%-22s %5.2f %2d %6.1f %6.1f %6.1f %7.0f %6.1f %7.4f %5d  %s%s%s" % (
            name, a["seconds"], a["channels"], a["peak"], a["rms"], a["lufs"], a["centroid"], a["onset_ms"], a["dc"],
            a["clipped"], "PASS" if ok else "FAIL", extra, ("  " + "; ".join(why)) if why else ""))
    print()
    print("%-18s %3s %7s %7s  %s" % ("event", "n", "LUFS~", "spread", "result"))
    for g in sorted(groups):
        vals = groups[g]
        rule = rule_for(g)
        need = rule[5] if rule else 1
        spread = max(vals) - min(vals)
        why = []
        if len(vals) < need:
            why.append("%d variants, need %d" % (len(vals), need))
        if spread > SPREAD_DB:
            why.append("variants differ by %.1f dB" % spread)
        fails += 1 if why else 0
        print("%-18s %3d %7.1f %7.1f  %s%s" % (g, len(vals), float(np.mean(vals)), spread, "FAIL" if why else "PASS",
                                             ("  " + "; ".join(why)) if why else ""))
    print()
    print("%d files, %d events, %d failed" % (len(files), len(groups), fails))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
