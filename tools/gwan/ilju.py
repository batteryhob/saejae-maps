"""Fit the open, single-row Songgotnijae gate to the path. Metres, +Z approach."""

import argparse
from pathlib import Path

from common import X, Y, Z, beam, face, groups, np, path, random, rnd, stone, tube, vec, write
from roof import M as GATE_SCALE, PX as GATE_PITCH, cap, covers, shaped

# Column centres and seat are set by the playable gap between the two cliffs.
POST = 4.60
RADIUS = 0.435
EAVE = 7.65

# Higgsfield f1708afc-032b-4dad-986a-5fd36f7509a0, |x| < 1.10, y > 2.101.
# 40th percentile y where ||z|-knot| < .022. Retain the section in the source
# so the original grey model is only needed to repeat these measurements.
KNOTS = np.linspace(0.12, 0.92, 11)
HEIGHTS = [
    2.648966, 2.580226, 2.514623, 2.459248, 2.403885, 2.352296,
    2.297572, 2.250565, 2.200897, 2.157685, 2.115944,
]
PROFILE = np.poly1d(np.polyfit(KNOTS, HEIGHTS, 2))
DEPTH = 3.20  # scan metres to world metres, drip at |z| = 1
WIDTH = 1.825 * DEPTH  # gable boards sit just inside the scanned ±1.85
ROWS = 8
PITCH = DEPTH / ROWS
SCALE = PITCH / 0.22
# Match the ratio of tile pitch to end-cap diameter on the three pass gates.
HALF = round(WIDTH / (SCALE * GATE_PITCH / GATE_SCALE))


def frame():
    # Keep the nine shaft tones, separately fitted to the two tall pine posts.
    stops = (0.435, 0.55, 0.77, 1.41, 2.08, 3.80, 4.88, 5.45, 5.85)
    tones = (0.62, 0.73, 0.85, 0.77, 0.94, 1.0, 0.95, 0.73, 0.62)
    for x in (-POST, POST):
        stone("Piers", x, 0, -0.65, 1.36, 1.36, 1.10)
        tube("Posts", "Pine", [vec(x, h, 0) for h in stops], RADIUS, lambda i, n: tones[i], 16, X)
        beam("Brackets", "Pine", (x, 5.70, 0), (1.0, 0.23, 1.0), 0.79)
        beam("Brackets", "Celadon", (x, 5.86, 0), (1.07, 0.11, 1.07), 0.93)

    # The low tie carries a row of transverse interlocking bracket sets.
    beam("Frame", "Pine", (0, 6.01, 0), (10.84, 0.52, 0.64), 0.88)
    beam("Frame", "Maru", (0, 6.24, 0), (10.93, 0.08, 0.71), 0.94)
    beam("Frame", "Celadon", (0, 6.35, 0), (11.03, 0.15, 0.76), 0.96)
    for x in np.linspace(-POST, POST, 5):
        for j, (h, length, pigment) in enumerate(
            ((6.44, 1.43, "Pine"), (6.64, 2.15, "Celadon"), (6.84, 2.87, "Pine"))
        ):
            beam("Brackets", pigment, (x, h, 0), (0.96 + 0.40 * j, 0.18, 0.51), 0.92)
            beam("Brackets", pigment, (x, h + 0.08, 0), (0.36, 0.21, length), 0.94)
            for s in (-1, 1):
                end = s * length / 2
                pin = vec(x, h + 0.08, end)
                tube("Brackets", "Maru", [pin - 0.01 * s * Z, pin + 0.025 * s * Z], 0.067, 0.98, 10)
                if j < 2:
                    beam("Brackets", "Pine", (x, h + 0.19, end - 0.25 * s), (0.97, 0.16, 0.20), 0.89)
        for s in (-1, 1):
            beam("Brackets", "Pine", (x + s * 0.48, 6.97, 0), (0.24, 0.21, 2.68), 0.88)
    for s in (-1, 1):
        beam("Frame", "Pine", (0, 7.10, s * 1.21), (11.2, 0.21, 0.28), 0.87)
        beam("Frame", "Celadon", (0, 7.22, s * 1.21), (11.35, 0.08, 0.33), 1.0)
    beam("Ceiling", "Pine", (0, 7.30, 0), (11.32, 0.17, 2.32), 0.73)
    for x in np.linspace(-5.43, 5.43, 15):
        beam("Ceiling", "Pine", (x, 7.15, 0), (0.14, 0.14, 2.22), 0.89)


def surface(side, s, t, u, dy=0):
    # Both gables run all the way to the eave. One uninterrupted rectangular
    # surface folds at the ridge instead of wrapping a hip around the ends.
    a = t / ROWS
    lift = (0.15 + 0.19 * a) * (u / HALF) ** 6
    fall = DEPTH * (PROFILE(a) - PROFILE(1))
    return vec(u * WIDTH / HALF, EAVE + fall + lift + dy * SCALE, s * t * PITCH)


def soffit(side, s, t, u):
    p = surface(side, s, t, u)
    p[1] = EAVE - 0.17 * SCALE - 0.08 * (1 - t / ROWS) + 0.34 * (u / HALF) ** 6
    return p


def gable(side):
    u = side * HALF
    x = side * (WIDTH - 0.042)
    for s in (-1, 1):
        line = [surface(False, s, t, u) for t in range(ROWS + 1)]
        for t, (a, b) in enumerate(zip(line, line[1:])):
            planks = [soffit(False, s, t, u), soffit(False, s, t + 1, u), b, a]
            if s == side:
                planks.reverse()
            face("Gables", "Pine", planks, rnd(0.73, 0.91))
        shaped(line, 1.02, M=SCALE)
        border = [p - Y * 0.17 + X * side * 0.022 for p in line]
        section = [(-0.09, -0.096), (0.09, -0.096), (0.09, 0.095), (-0.09, 0.095)]
        path("Gables", "Celadon", border, section, 0.87)
        for p in border[1:-1]:
            tube("GableEnds", "Maru", [p, p + 0.122 * side * X], 0.058, 0.99, 10)
        cap("HipEnds", line[-1] + Y * 0.063, Z * s, 0.092, 1.0, scale=SCALE)
    seat = soffit(False, 1, 0, u)[1]
    beam("Gables", "Pine", (x, seat + 0.12, 0), (0.24, 0.25, DEPTH * 1.94), 0.91)
    beam("Gables", "Maru", (x, seat + 0.27, 0), (0.26, 0.06, DEPTH * 1.82), 0.98)
    height = surface(False, 1, 0, u)[1] - seat
    beam("Gables", "Celadon", (x, seat + height * 0.5, 0), (0.23, height, 0.16), 0.89)


def roof():
    for s in (-1, 1):
        covers(False, s, point=surface, underside=soffit, T=ROWS, L=HALF - ROWS, H=ROWS, M=SCALE)
        gable(s)
    # Keep the ridge cap projection independent of the number of tile courses.
    reach = HALF * 1.025
    spine = [surface(False, 1, 0, u) for u in np.linspace(-reach, reach, 41)]
    for p in spine:
        p[1] += 0.155 * (p[0] / WIDTH) ** 8
    shaped(spine, 1.58, M=SCALE)
    for p, s in ((spine[0], -1), (spine[-1], 1)):
        cap("RidgeEnds", p + Y * 0.10, s * X, 0.15, 1.0, scale=SCALE)


def build(output):
    groups.clear()
    random.seed(318)
    frame()
    roof()
    output.mkdir(parents=True, exist_ok=True)
    for paint, name in ((False, "ilju-clay.glb"), (True, "ilju.glb")):
        write(output / name, paint, scene="Ilju", generator="Saejae / fitted tiled iljumun")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    build(parser.parse_args().output)
