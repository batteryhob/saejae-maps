"""Measure both sides of *every* trail, including stretches far from visibility tests."""
from collections import defaultdict
import math
from statistics import median


def profile(trails, points, roots):
    # 30 m is the near-tree LOD range on this build. Index by 30 m bins.
    cells = defaultdict(list)
    for x, z in roots:
        cells[math.floor(x/30), math.floor(z/30)].append((x, z))
    samples, line_count = [], 0
    total = empty = far = 0.0
    runs = []
    for name, line in trails.items():
        line_count += 1
        run = None
        for a, b in zip(line, line[1:]):
            length = math.dist(a, b)
            if not length:
                continue
            n = math.ceil(length/2)
            step = length/n
            for i in range(n):
                x, z = [p+(q-p)*(i+0.5)/n for p, q in zip(a, b)]
                cell_x, cell_z = math.floor(x/30), math.floor(z/30)
                count = sum((x-rx)**2+(z-rz)**2 <= 900
                            for dx in (-1, 0, 1) for dz in (-1, 0, 1)
                            for rx, rz in cells.get((cell_x+dx, cell_z+dz), ()))
                samples.append(count)
                total += step
                if all(math.dist((x, z), p) > 30 for p in points):
                    far += step
                if count:
                    run = None
                    continue
                empty += step
                pos = [round(x, 2), round(z, 2)]
                if run is None:
                    run = dict(trail=name, start=pos, length_m=0.0)
                    runs.append(run)
                run["end"] = pos
                run["length_m"] += step
    if not samples:
        raise ValueError("No trail samples")
    for run in runs:
        run["length_m"] = round(run["length_m"], 2)
    return dict(lines=line_count, samples=len(samples), length_m=round(total, 2),
                beyond_sight_m=round(far, 2), median_30m=median(samples),
                empty_m=round(empty, 2), gaps=sorted(runs, key=lambda x: -x["length_m"]))
