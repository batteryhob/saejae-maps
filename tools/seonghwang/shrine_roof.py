"""Refit the small gable roof to the Higgsfield cabinet. Y up, metres, +Z front."""

from itertools import pairwise

import numpy as np
from common import X, Y, Z, beam, face, path, push, rnd, tube, vec
from roof import cap

# Half span and run of the original eaves. The rim covers the exposed ends
# of the pans. One rafter tail per pan, half a pitch from the cover tiles.
SPAN, RUN = 0.705, 0.492
PITCH = 0.133
ROLLS = np.arange(-5, 6) * PITCH
PANS = (ROLLS[1:] + ROLLS[:-1]) / 2
STATIONS = np.linspace(0, 1, 13)


def level(x, t):
    # Centre section from the scan, with the corner lift shared by all layers.
    return 1.873 - 0.35 * t + 0.127 * t * t + (0.022 + 0.020 * t) * (x / SPAN) ** 4


def point(s, x, t, dy=0):
    return vec(x, level(x, t) + dy, s * RUN * t)


def side_panel(name, paint, corners, tone):
    # Unbroken UVs across the whole gable. Grain runs vertically on boards
    # and follows the slope on blue clay.
    p = np.array(corners)
    uv = p[:, [2, 1]] / [0.64, 1.04]
    if paint == "Giwa":
        uv = uv[:, ::-1]
    push(name, paint, p, uv, tone, [[0, 1, 2], [0, 2, 3]])


def deck(s):
    # Continuous bedding and shaded soffit, all the way to both gable edges.
    xs = np.r_[-SPAN, ROLLS, SPAN]
    for x0, x1 in pairwise(xs):
        for a, b in pairwise(STATIONS):
            p = np.array(
                [point(s, x0, a), point(s, x0, b), point(s, x1, b), point(s, x1, a)]
            )[::s]
            face("Pantiles", "Giwa", p, 0.82, meter=0.4)
            face("Soffits", "Pine", p[::-1] - 0.048 * Y, 0.54, meter=0.4)
    for side in (-1, 1):
        x = SPAN * side
        for a, b in pairwise(STATIONS):
            p, q = point(s, x, a), point(s, x, b)
            side_panel(
                "Fascia",
                "Giwa",
                [p, q, q - 0.048 * Y, p - 0.048 * Y][:: s * side],
                0.71,
            )

    # Tile edge in front of the bedding, with a much narrower timber lip below it.
    for name, pigment, t, low, high, tint in [
        ("Fascia", "Giwa", 0.986, -0.042, 0.006, 0.90),
        ("Eaves", "Maru", 0.936, -0.058, -0.039, 0.80),
    ]:
        path(
            name,
            pigment,
            [point(s, x, t) for x in xs],
            [(-0.012, low), (0.012, low), (0.012, high), (-0.012, high)],
            tint,
            scale=0.45,
        )


def tiles(s):
    # Broad concave pans between the half-round rolls. A raised lip at each
    # overlap catches light without a second, coplanar surface.
    courses = [
        0,
        0.16,
        0.226,
        0.25,
        0.259,
        0.40,
        0.476,
        0.50,
        0.509,
        0.65,
        0.726,
        0.75,
        0.759,
        0.92,
        1.00,
    ]
    for x in PANS:
        profiles = []
        for t in courses:
            lap = 0.004 if t in (0.25, 0.50, 0.75) else 0
            profiles.append(
                [
                    (u * PITCH, 0.006 + lap + 0.014 * (2 * u) ** 2)
                    for u in (0.5, 0.25, 0, -0.25, -0.5)
                ]
            )
        path(
            "Pantiles",
            "Giwa",
            [point(s, x, t) for t in courses],
            profiles,
            0.91,
            close=False,
            caps=False,
            scale=0.4,
        )
    courses[-1] = 1.032
    angles = np.linspace(-0.20, np.pi + 0.20, 7)
    half_round = np.c_[np.cos(angles), np.sin(angles)]
    for x in ROLLS:
        points = [point(s, x, t, 0.006) for t in courses]
        profiles = [
            half_round * (0.037 if t in (0.25, 0.50, 0.75) else 0.034) for t in courses
        ]
        tint = rnd(0.94, 1.0)
        path(
            "Giwa",
            "Giwa",
            points,
            profiles,
            lambda i, n, tint=tint: (
                tint * (0.86 if courses[i] in (0.259, 0.509, 0.759) else 1.0)
            ),
            scale=0.46,
        )
        cap("Maksae", points[-1], s * Z, 0.061, vec(1, 0.984, 0.96), scale=0.615)


def carpentry(s):
    # Front and rear lintels, with round rafter tails under the timber lip.
    beam("Frame", "Pine", (0, 1.553, s * 0.270), (1.17, 0.089, 0.092), 0.81)
    beam("Eaves", "Maru", (0, 1.519, s * 0.311), (1.13, 0.019, 0.027), 0.94)
    beam("Frame", "Pine", (0, 1.603, s * 0.271), (1.278, 0.047, 0.079), 0.66)
    beam("Frame", "Pine", (0, 1.629, s * 0.26), (1.01, 0.094, 0.048), 0.52)
    # Centre stud and projecting purlin end on the gable.
    beam("Frame", "Maru", (s * 0.506, 1.65, 0), (0.045, 0.274, 0.055), 0.73)
    beam("Frame", "Pine", (s * 0.575, 1.757, 0), (0.169, 0.071, 0.084), 0.80)
    beam("GableEnds", "Maru", (s * 0.659, 1.757, 0), (0.014, 0.054, 0.064), 0.86)
    for z in (-0.271, 0.271):
        beam("GableEnds", "Maru", (s * 0.638, 1.603, z), (0.011, 0.037, 0.062), 0.82)
    outward = s * Z
    for x in PANS:
        end = point(s, x, 0.944, -0.094)
        pts = [
            point(s, x, 0.045, -0.084),
            point(s, x, 0.50, -0.084),
            point(s, x, 0.75, -0.088),
            end,
        ]
        tube("Rafters", "Pine", pts, 0.033, 0.80, 10)
        tube(
            "RafterEnds",
            "Maru",
            [end - 0.006 * outward, end + 0.013 * outward],
            0.030,
            0.65,
            10,
        )
        tube(
            "RafterEnds",
            "Maru",
            [end + 0.011 * outward, end + 0.016 * outward],
            0.023,
            0.75,
            10,
        )

    # Recessed gable wall behind the bargeboards. Close both slopes and let
    # the edge of the boards terminate inside the roof bed.
    for side in (-1, 1):
        x = side * 0.498
        for a, b in pairwise(STATIONS[:8]):
            p, q = point(s, x, a, -0.034), point(s, x, b, -0.034)
            side_panel(
                "Gables",
                "Pine",
                [p, q, vec(x, 1.503, q[2]), vec(x, 1.503, p[2])][:: s * side],
                0.64,
            )
    # Single sweep over the peak avoids intersecting cut ends on the gable.
    for x, depth, width, height, count, tint in [
        (SPAN * 0.972, -0.058, 0.019, 0.020, 12, 0.73),
        (0.519, -0.062, 0.020, 0.022, 8, 0.85),
    ]:
        ts = STATIONS[: count + 1]
        spine = [point(-1, s * x, t, depth) for t in ts[:0:-1]] + [
            point(1, s * x, t, depth) for t in ts
        ]
        path(
            "Eaves",
            "Maru",
            spine,
            [(-width, -height), (width, -height), (width, height), (-width, height)],
            tint,
            scale=0.48,
        )


def roof():
    beam("Frame", "Maru", (0, 1.495, 0), (1.095, 0.055, 0.636), 0.83)
    for s in (-1, 1):
        deck(s)
        tiles(s)
        carpentry(s)

    # Slightly swept ridge over the joint between the two slopes.
    xs = np.linspace(-SPAN, SPAN, 25)
    centers = [point(1, x, 0, 0.053 + 0.03 * (x / SPAN) ** 4) for x in xs]
    path(
        "Ridges",
        "Giwa",
        centers,
        [
            (-0.067, -0.107),
            (0.067, -0.107),
            (0.056, -0.035),
            (0.030, 0.034),
            (-0.030, 0.034),
            (-0.056, -0.035),
        ],
        0.82,
        scale=0.53,
    )
    tube("Ridges", "Giwa", [p + 0.022 * Y for p in centers], 0.039, 0.96, 12)
    for s in (-1, 1):
        cap(
            "RidgeEnds",
            centers[0 if s < 0 else -1] + 0.022 * Y,
            s * X,
            0.071,
            1.0,
            scale=0.60,
        )
