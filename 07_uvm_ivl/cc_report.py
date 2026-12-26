#!/usr/bin/env python3
"""Merge Verilator coverage files and report code coverage of 01_rtl and the FSM cover points."""
import re
import sys

points = {}
for name in sys.argv[1:]:
    with open(name, errors="replace") as f:
        for line in f:
            m = re.match(r"C '(.*)' (\d+)$", line.rstrip("\n"))
            if not m:
                continue
            keys = dict(kv.split("\x02", 1) for kv in m.group(1).split("\x01") if "\x02" in kv)
            fsm = keys["page"].startswith("v_user")
            if not fsm and "01_rtl" not in keys.get("f", ""):
                continue
            # merge instances: one point per source item
            key = tuple(sorted((k, v) for k, v in keys.items() if k != "h"))
            points[key] = (keys, points.get(key, (None, 0))[1] + int(m.group(2)))

groups, holes = {}, []
for keys, count in points.values():
    kind = keys["page"].split("/")[0].replace("v_", "").replace("user", "fsm")
    hit, total = groups.get(kind, (0, 0))
    groups[kind] = (hit + (count > 0), total + 1)
    if not count:
        holes.append(f"HOLE {kind:7} {keys['f'].split('/')[-1]}:{keys['l']} {keys.get('o', '')}")

out = sorted(holes)
for kind, (hit, total) in sorted(groups.items()):
    out.append(f"{kind:7} {hit}/{total}  {100 * hit / total:.1f}%")
with open("code_coverage_report.txt", "w") as f:
    f.write("\n".join(out) + "\n")
print("\n".join(out))
