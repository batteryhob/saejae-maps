"""Fit Hakdungjibong's two-storey gate to the existing arch and hinge spacing."""
import argparse
from pathlib import Path

import joinery
import roof
from common import X, Y, Z, beam, groups, np, path, random, unit, vec, write
from stone import stonework

# Higgsfield 84940e47-1419-4885-8f9f-f33bdcc57510. 68th percentile of
# Y for |X| < 3 and ||Z| - knot| < .055, at Y=6.33..8.18 and 9.40..11.86.
# Two eaves occupy 6.55 and 5.57 scan units either side of the centre.
LOW = np.poly1d(np.polyfit(np.linspace(2.2, 3.54, 10), [
     7.440659, 7.334269, 7.248845, 7.136051, 7.029168,
     6.918046, 6.778957, 6.661817, 6.437837, 6.524223], 2))
HIGH = np.poly1d(np.polyfit(np.linspace(.32, 2.68, 14), [
     11.038682, 10.901398, 10.763055, 10.64015, 10.525748, 10.426834,
     10.306311, 10.202857, 10.083514, 9.923475, 9.827695, 9.657501,
     9.533176, 9.544844], 2))
# Use the same eave pitch, wall, hinges and door pair as the three pass gates.
# Each tier is seated on its bearing course, with no second ridge under the deck.
T, L, START = roof.T, roof.L, 5
EAVE_X, EAVE_Z = (T + L) * roof.PX, T * roof.PZ
SCALE = 5.57 / 6.55
FIT = 15.75 / 18  # gwan/wall.gd
BED = (joinery.BASE + joinery.BED) * joinery.UNIT
# The beam centre is at 0.226; subtract its half-depth and the deck level.
HEADROOM = (.226 - .014 - joinery.DECK) * joinery.UNIT
LOW_SHIFT = 3.67 / FIT - HEADROOM
HIGH_SHIFT = 3.30 / FIT - HEADROOM * SCALE
SILL = 25.45 + LOW_SHIFT
UPPER = SILL - BED * SCALE


def skirt(side, s, t, u, dy=0):
    a = (t - START) / (T - START)
    # Match the upper ring to the timber frame, flaring towards the corners.
    neck = 12.15 * SCALE
    x = neck + (EAVE_X - neck) * a
    z = EAVE_Z * t / T
    edge = abs(u / (t if side else t + L))
    lift = (.20 * edge**2 + .98 * edge**6) * (.2 + .8 * a)
    fall = 3.24 * (LOW(2.2 + 1.34 * a) - LOW(3.54))
    h = roof.point(False, 1, T, 0)[1] + LOW_SHIFT + lift + fall + dy * roof.M
    return vec(s * x, h, z * u / t) if side else vec(x * u / (t + L), h, s * z)


def under(side, s, t, u):
    p = skirt(side, s, t, u)
    p[1] = roof.underside(side, s, t, u)[1] + LOW_SHIFT
    return p


def lower_roof():
    for s in (-1, 1):
        for side in (False, True):
            roof.covers(side, s, begin_at=START, point=skirt, underside=under, T=T, L=L)
        for sign in (-1, 1):
            hip = [skirt(False, sign, t, s * (L + t), .007)
                   for t in np.linspace(START, T + .16, 21)]
            hip[-1][1] += .051 * roof.M
            roof.shaped(hip, 1.05)
            roof.cap("HipEnds", hip[-1] + Y * .053 * roof.M, s * X + sign * Z, .113, 1.0)
            tail = [under(False, sign, t, s * (L + t)) - Y * .13
                    for t in np.linspace(START, T, 17)]
            path("HipWood", "Pine", tail, roof.M * np.array(
                [(-.074, -.068), (.074, -.068), (.074, .05), (-.074, .05)]), .96)


# Fit the upper scan's curve without moving the lip or ridge. Apply the
# same vertical warp to caps and hips so adjoining courses stay continuous.
RAW = np.linspace(0, 1, 25)
SOURCE = np.array([roof.point(False, 1, t * roof.T, 0)[1] for t in RAW])
TARGET = HIGH(2.68 * RAW)
TARGET = SOURCE[-1] + np.ptp(SOURCE) * (TARGET - TARGET[-1]) / np.ptp(TARGET)
BLEND = .5 * (SOURCE + TARGET)


def crown(vertices, normals):
    y = vertices[:, 1]
    slope = np.interp(y, SOURCE[::-1], np.gradient(BLEND, SOURCE)[::-1], left=1, right=1)
    y += np.interp(y, SOURCE[::-1], (BLEND - SOURCE)[::-1], left=0, right=0)
    normals[:, 1] /= slope
    normals[:] = unit(normals)


def fit_storey(upper):
    # Shorten only the shaft between the tinted ends. All framing and
    # roofing above it follow as one assembly, without squashing the tiles.
    shift = HIGH_SHIFT if upper else LOW_SHIFT
    offsets = {k: len(v) for k, v in groups.items()}
    joinery.joinery()
    if upper:
        roof.roof()
    for key, chunks in groups.items():
        name, _ = key
        for v, n, uv, color, f in chunks[offsets.get(key, 0):]:
            if upper:
                crown(v, n)
                v *= SCALE
                v[:, 1] += UPPER
            if name in ("Piers", "Rails", "Maru"):
                continue
            if name == "Posts":
                # Tube segments are separate chunks. Use the storey datum.
                y = (v[:, 1] - UPPER) / SCALE if upper else v[:, 1]
                span = np.clip((y - 15.6) / 2.55, 0, 1)
                v[:, 1] += span * shift
            elif name != "Frame" or v[:, 1].mean() > (SILL + .75 if upper else 15.0):
                v[:, 1] += shift


def build(output):
    groups.clear()
    random.seed(98)
    stonework()
    random.seed(318)
    fit_storey(False)
    lower_roof()
    # Hide the opening in the lower roof inside the bearing ring.
    beam("Frame", "Pine", (0, SILL - 2.2, 0), (25.63 * SCALE, 4.4, 9.0 * SCALE), .68)
    beam("Frame", "Celadon", (0, SILL - .2, 0), (26.85 * SCALE, .34, 10.32 * SCALE), .86)
    beam("Frame", "Maru", (0, SILL - .02, 0), (27.17 * SCALE, .11, 10.50 * SCALE), .92)
    fit_storey(True)
    output.mkdir(parents=True, exist_ok=True)
    for name, paint in (("summit", True), ("summit-clay", False)):
        write(output / (name + ".glb"), paint, scene="Summit", generator="Saejae / fitted two-storey gwan")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    build(parser.parse_args().output)
