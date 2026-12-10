"""Reads a Godot log made with AUDIO_LOG=1 and reports how often each sound fired.

    AUDIO_LOG=1 godot --headless --path . -- --auto --until=20 > log.txt 2>&1
    python tools/audio/trace_report.py log.txt [--max-per-second=8]

Per sound: count, rate per second over the run, the most in any one second, the shortest gap between
two of them. All sounds together: the busiest second. FAIL if any sound fires more often in one
second than the limit (spam), or if a line with ERROR is in the log.
"""
import re
import sys
from collections import defaultdict

LINE = re.compile(r"^audio t=([0-9.]+) (\w+) v=(\d+) db=(-?[0-9.]+)")
# footsteps of two running fighters and blade work are the legitimately busy ones
LIMITS = {"step": 12, "cloth": 5}


def main():
    path = sys.argv[1]
    limit = 8
    for a in sys.argv[2:]:
        if a.startswith("--max-per-second="):
            limit = int(a.split("=")[1])
    times = defaultdict(list)
    variants = defaultdict(set)
    errors = 0
    last_t = 0.0
    with open(path, errors="replace") as f:
        for line in f:
            if "ERROR" in line:
                errors += 1
            m = LINE.match(line.strip())
            if m:
                t = float(m.group(1))
                times[m.group(2)].append(t)
                variants[m.group(2)].add(int(m.group(3)))
                last_t = max(last_t, t)
            m = re.match(r"^audio summary t=([0-9.]+)", line.strip())
            if m:
                last_t = max(last_t, float(m.group(1)))
    if not times:
        print("FAIL  no audio lines in", path)
        return 1
    fails = 0
    print("run length %.1f s, %d sounds played, %d ERROR lines" % (last_t, sum(len(v) for v in times.values()), errors))
    print("%-18s %5s %7s %9s %8s %8s  %s" % ("sound", "count", "per s", "max in 1s", "min gap", "variants", "result"))
    every = []
    for name in sorted(times):
        ts = sorted(times[name])
        every += ts
        busiest = max(sum(1 for u in ts if t <= u < t + 1.0) for t in ts)
        gap = min((b - a for a, b in zip(ts, ts[1:])), default=float("nan"))
        cap = LIMITS.get(name, limit)
        ok = busiest <= cap
        fails += 0 if ok else 1
        print("%-18s %5d %7.2f %9d %8.2f %8d  %s" % (name, len(ts), len(ts) / max(last_t, 0.001), busiest, gap, len(variants[name]),
                                                    "PASS" if ok else "FAIL (more than %d in a second)" % cap))
    every.sort()
    busiest = max(sum(1 for u in every if t <= u < t + 1.0) for t in every)
    print("busiest second, all sounds: %d" % busiest)
    if errors:
        fails += 1
    print("PASS" if fails == 0 else "FAIL (%d)" % fails)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
