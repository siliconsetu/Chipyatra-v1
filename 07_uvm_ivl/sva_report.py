#!/usr/bin/env python3
"""Summarise SVA results from the replay logs of all tests."""
import sys

hits, fails = {}, {}
for name in sys.argv[1:]:
    test = name.split("/")[-2]
    with open(name) as f:
        for line in f:
            w = line.split()
            if line.startswith("SVAHIT"):
                hits[w[1]] = hits.get(w[1], 0) + int(w[2])
            elif line.startswith("SVAFAIL"):
                n, tests = fails.get(w[1], (0, set()))
                fails[w[1]] = (n + 1, tests | {test})

lowpower_only = {"gate_closed", "gate_open"}
lp = hits.get("gate_open", 0) > 0
out, passed, failed, vacuous = [], 0, 0, 0
for name, n in hits.items():
    if name in lowpower_only and not lp:
        continue
    bad, tests = fails.get(name, (0, set()))
    if bad:
        status, failed = "FAIL", failed + 1
    elif not n:
        status, vacuous = "VACUOUS", vacuous + 1
    else:
        status, passed = "PASS", passed + 1
    extra = f"  e.g. {sorted(tests)[0]}" if bad else ""
    out.append(f"{status:8} {name:22} occurred {n:6}  failed {bad}{extra}")
out.append(f"SVA: {passed} passed, {failed} failed, {vacuous} vacuous")
with open("sva_report.txt", "w") as f:
    f.write("\n".join(out) + "\n")
print("\n".join(l for l in out if not l.startswith("PASS")))
