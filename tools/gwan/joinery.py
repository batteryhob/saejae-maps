"""Timber work for the three-bay gate, using the pavilion's profiles and washes.

Dimensions are in the unscaled clay scan so the two roof seats and the bearing
course can be inspected against sections of raw.glb. Only the builder converts
these to the gate mesh's metre axes.
"""

from common import X, Y, beam, np, rnd, stone, tube, vec

UNIT = 18.0
BASE = 0.867712
POSTS = (-0.661, -0.231, 0.231, 0.661)
ROW = 0.2425
DECK = -0.060
BED = -0.103


def at(x, y, z):
    return vec(x, y + BASE, z) * UNIT


def block(part, pigment, center, size, tint):
    beam(part, pigment, at(*center), np.asarray(size) * UNIT, tint)


def footing():
    # The rebate around the sill keeps the stone shoulder and timber distinct.
    block("Piers", "Granite", (0, BED + 0.005, 0), (1.48, 0.012, 0.609), 0.82)
    block("Frame", "Pine", (0, -0.082, 0), (1.464, 0.021, 0.599), 0.76)
    block("Frame", "Pine", (0, -0.069, 0), (1.484, 0.0058, 0.615), 0.96)
    # Outside skirt, transverse joists, then short fields of maru boards,
    # matching the orientation and the stagger of the approved pavilion.
    for sign in (-1, 1):
        block("Maru", "Maru", (0, -0.064, sign * 0.294), (1.48, 0.008, 0.024), 0.83)
        block("Maru", "Maru", (sign * 0.729, -0.064, 0), (0.022, 0.008, 0.564), 0.84)
    centers = [-0.705]
    for start, end in zip(POSTS, POSTS[1:]):
        centers.extend(np.linspace(start, end, 3)[:-1])
    centers.extend([POSTS[-1], 0.705])
    for x in centers:
        block("Maru", "Maru", (x, -0.064, 0), (0.026, 0.008, 0.564), 0.84)
    for left, right in zip(centers, centers[1:]):
        count = 16 if right - left > 0.08 else 1
        pitch = 0.564 / count
        for i in range(count):
            block(
                "Maru",
                "Maru",
                ((left + right) * 0.5, -0.0638, (i + 0.5) * pitch - 0.282),
                (right - left - 0.026, 0.00725, pitch - 0.0004),
                rnd(0.87, 1.0),
            )


def column(x, z):
    # Nine tone rings and a smooth 16-sided shaft, like the jeongja.
    stone(
        "Piers",
        x * UNIT,
        z * UNIT,
        at(0, DECK - 0.002, 0)[1],
        0.081 * UNIT,
        0.081 * UNIT,
        0.012 * UNIT,
    )
    stops = (-0.052, -0.048, -0.037, -0.008, 0.021, 0.092, 0.143, 0.170, 0.182)
    values = (0.62, 0.73, 0.85, 0.77, 0.94, 1.0, 0.95, 0.73, 0.62)
    tube("Posts", "Pine", [at(x, h, z) for h in stops], 0.030 * UNIT, lambda i, n: values[i], 16, X)
    # Square bearing block, jade collar, then interlocked arms. Offset the two
    # directions in height so the end grain stays clear at a grazing angle.
    block("Brackets", "Pine", (x, 0.184, z), (0.074, 0.019, 0.074), 0.79)
    block("Brackets", "Celadon", (x, 0.197, z), (0.080, 0.008, 0.080), 1.0)
    for j, (h, length, width) in enumerate(
        ((0.207, 0.116, 0.036), (0.226, 0.152, 0.033), (0.245, 0.192, 0.030))
    ):
        pigment = "Celadon" if j == 1 else "Pine"
        block("Brackets", pigment, (x, h, z), (length, 0.016, width), 0.84 + 0.06 * j)
        block("Brackets", pigment, (x, h + 0.0065, z), (width, 0.016, length), 0.84 + 0.06 * j)
        # Exposed circular end plugs on the front and back faces only.
        end = length * 0.5
        side = 1 if z > 0 else -1
        if j != 1:
            tube(
                "Brackets",
                "Maru",
                [at(x, h + 0.0065, z + side * q) for q in (end - 0.002, end + 0.002)],
                0.0054 * UNIT,
                0.96,
                10,
            )
    # The upper seat runs out to the paired beams under the outer rafters.
    for side in (-1, 1):
        block("Brackets", "Pine", (x + side * 0.041, 0.254, z), (0.019, 0.023, 0.149), 0.89)
        block("Brackets", "Pine", (x + side * 0.041, 0.27055, z), (0.024, 0.012, 0.176), 0.82)
    block("Brackets", "Pine", (x, 0.264, z), (0.231, 0.014, 0.038), 0.81)
    block("Brackets", "Pine", (x, 0.275, z), (0.029, 0.016, 0.225), 0.94)


def rail_run(first, last, intervals, posts):
    # Balusters are perpendicular to the same uninterrupted handrail.
    start, end = np.array(first), np.array(last)
    delta = end - start
    axis = delta / np.linalg.norm(delta)
    lateral = np.abs(np.cross(Y, axis))
    for h, depth, width, tint in [
        (-0.0545, 0.012, 0.017, 0.76),
        (-0.024, 0.007, 0.012, 0.86),
        (-0.003, 0.009, 0.015, 0.87),
        (0.0035, 0.0045, 0.019, 1.0),
    ]:
        block(
            "Rails",
            "Pine",
            0.5 * (end + start) + Y * h,
            delta - axis * (0.020 + 0.1 * depth) + lateral * width + Y * depth,
            tint,
        )
    for low, high, n in zip(posts, posts[1:], intervals):
        for i in range(1, n):
            center = start + axis * (low + (high - low) * i / n)
            block("Rails", "Pine", center - 0.028 * Y, (0.010, 0.043, 0.010), rnd(0.79, 0.98))
    # Full-height stanchions meet exactly at the corners. The short sides
    # reuse the ones on the long runs.
    for t in posts if axis[0] else posts[1:-1]:
        p = start + axis * t
        block("Rails", "Pine", p - 0.0255 * Y, (0.022, 0.072, 0.022), 0.90)
        block("Rails", "Pine", p + 0.010 * Y, (0.025, 0.004, 0.025), 0.99)


def upper_frame():
    for sign in (-1, 1):
        # The post-to-post lintels and their fine maru reveal.
        for h, m, d, w, reach, value in [
            (0.226, "Pine", 0.028, 0.038, 0.046, 0.90),
            (0.241, "Maru", 0.004, 0.041, 0.049, 0.96),
            (0.253, "Celadon", 0.020, 0.044, 0.059, 1.0),
            (0.269, "Pine", 0.014, 0.049, 0.066, 0.78),
        ]:
            block("Frame", m, (0, h, ROW * sign), (2 * (POSTS[-1] + reach), d, w), value)
            block("Frame", m, (POSTS[-1] * sign, h + 0.001, 0), (w, d, 2 * (ROW + reach)), value)
        # Outer purlin, below the swept rafters.
        block("Frame", "Pine", (0, 0.282, 0.309 * sign), (1.518, 0.020, 0.024), 0.87)
        block("Frame", "Pine", (sign * 0.728, 0.281, 0), (0.025, 0.020, 0.681), 0.86)
        block("Frame", "Celadon", (0, 0.293, 0.309 * sign), (1.531, 0.006, 0.027), 0.93)
        block("Frame", "Celadon", (sign * 0.728, 0.294, 0), (0.027, 0.006, 0.698), 0.93)
    for x in POSTS[1:3]:
        block("Frame", "Pine", (x, 0.237, 0), (0.029, 0.037, 0.51), 0.89)
    # Close the centre against the upper roof. There is no view through
    # the wall plates from below, even between ceiling boards.
    block("Ceiling", "Pine", (0, 0.322, 0), (1.445, 0.036, 0.593), 0.63)
    count = 18
    pitch = 0.632 / count
    for j in range(count):
        block(
            "Ceiling",
            "Maru",
            (0, 0.301, (j + 0.5 - count / 2) * pitch),
            (1.486, 0.008, pitch),
            0.83,
        )
    for left, right in zip(POSTS, POSTS[1:]):
        for x in np.linspace(left, right, 7)[:-1]:
            block("Ceiling", "Pine", (x, 0.287, 0), (0.014, 0.021, 0.582), 0.87)
    block("Ceiling", "Pine", (POSTS[-1], 0.287, 0), (0.014, 0.021, 0.582), 0.87)


def joinery():
    footing()
    rx, rz = 0.731, 0.294
    for side in (-1, 1):
        for x in POSTS:
            column(x, side * ROW)
        rail_run(
            (-rx, 0, side * rz),
            (rx, 0, side * rz),
            (1, 7, 7, 7, 1),
            [0] + [x + rx for x in POSTS] + [2 * rx],
        )
        rail_run(
            (side * rx, 0, -rz), (side * rx, 0, rz), (1, 8, 1), (0, rz - ROW, rz + ROW, 2 * rz)
        )
    upper_frame()
