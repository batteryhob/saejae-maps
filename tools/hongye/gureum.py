"""Fit the unpainted Higgsfield bridge to the two crossings in K. Local X runs along the deck."""
from dataclasses import dataclass
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse
import math
import random

import numpy as np
from scipy.signal import find_peaks
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from fit import _glb, clean_shell, common as c, fs, read_sculpt, relief

SOURCE = "dff034a4301d9662cb5eb84f52fa8a9dbdd5adfee6cecc8ee33c05aab77f201c"


@dataclass(frozen=True)
class Crossing:
    name: str
    length: float
    rise: float
    sag: float
    bays: int
    # Extra lift over the ground hump at the start, and heights of the two stays.
    lift: float
    stays: tuple[float, float]

    @property
    def half(self):
        return self.length / 2

    @property
    def anchor(self):
        return self.half - 1.36


EAST = Crossing("east", math.hypot(67, 6), 2., 5.60, 40, .044, (.17, -.02))
WEST = Crossing("west", math.hypot(57, 3), .6, 4.75, 34, 0., (.04, -.07))
SIDES = (-1, 1)
CABLE = 1.78
POST = 1.94
CROWN = 1.91
X = c.X


def deck(x, span=EAST):
    """Height relative to the chord. The straight ends clear the rock on both banks.
    Ease from the flat thresholds into a parabola; see hongye/span.gd.
    """
    t = np.maximum(0., .45 - np.abs(x) / span.length)
    u = np.where(t < .025, t * t / .05, t - .0125) / .4375
    return -span.sag * u * (2. - u)


def hawser(points, radius):
    """Three laid strands. Carry the groove in the wash as well as the silhouette."""
    distance = np.r_[0., np.linalg.norm(np.diff(points, axis=0), axis=1).cumsum()]
    phase = np.arange(12) * (math.tau / 12) + distance[:, None] * (math.tau / 1.24)
    r = np.where(np.arange(12) % 4 == 0, .78, 1.) * radius
    strand = np.stack((r*np.cos(phase), r*np.sin(phase)), axis=2)
    chunks = c.groups["Ropes", "Maru"]
    first = len(chunks)
    c.path("Ropes", "Maru", points, strand, .72, soft=True, scale=.28)
    tint = [.60, .98, 1.09, .90]
    for j in range(12):
        wash = chunks[first+j][3]
        wash[:len(points)] *= tint[j%4]
        wash[len(points):] *= tint[(j+1)%4]


def ferrule(at, levels, tone):
    """Faceted timber moulding, with a planed lip just above the darker undercut."""
    angles = (np.arange(12) + .5) * math.tau / 12
    rings = np.array([r for _, r in levels])[:, None, None] * np.stack(
        [np.cos(angles), np.sin(angles)], axis=-1)
    c.path("Bindings", "Pine", [at + h * c.Y for h, _ in levels], rings, tone,
           up=X, scale=.33)


def post(v, f, span):
    """Keep the upright with the intact crown. The two far posts in the scan are smaller."""
    x, y, z = v.T
    keep = (x > 0.395) & (x < 0.452) & (z > 0.074) & (y > -0.045)
    f = f[keep[f].all(axis=1)]
    conn = coo_matrix((np.ones(f.size), (f.ravel(), np.roll(f, 1, axis=1).ravel())),
                      shape=(len(v), len(v)))
    _, labels = connected_components(conn, directed=False)
    f = f[labels[f[:, 0]] == np.argmax(np.bincount(labels))]
    take, remap = np.unique(f, return_inverse=True)
    # Trim the plank and old cable sockets underneath new mortise and rope wrappings.
    p = (v[take] - [0.423, -0.059, 0.106]) * 16.8
    p, t = fs.simplify(p, remap.reshape(-1, 3), target_count=6500)
    # Remove loose vertices and collapsed cut triangles before welding the ink outline.
    a, b, d = p[t].transpose(1, 0, 2)
    t = t[np.linalg.norm(np.cross(b - a, d - a), axis=1) > 1e-8]
    t = clean_shell(t)
    rims = t[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    _, first, incidence = np.unique(np.sort(rims, axis=1), axis=0, return_index=True, return_counts=True)
    assert incidence.max() == 2
    border = rims[first[incidence == 1]]
    # Close the shaft underneath the foot binding and the old socket under the hawser.
    successors = dict(border)
    assert len(successors) == len(border) and set(successors) == set(successors.values())
    caps = []
    while successors:
        start = next(iter(successors))
        ring = [start]
        while (nxt := successors.pop(ring[-1])) != start:
            ring.append(nxt)
        if p[ring, 1].max() < .5:
            p[ring, 1] = .21
        center = len(p)
        p = np.vstack((p, p[ring].mean(axis=0)))
        caps.extend([b, a, center] for a, b in zip(ring, ring[1:] + ring[:1]))
    t = np.vstack((t, caps))
    keep, inverse = np.unique(t, return_inverse=True)
    p, t = p[keep], inverse.reshape(-1, 3)
    # Fit the sculpt's shaft to the scale of the other local joinery. Round off
    # the sockets without straightening the hewn surface. Keep the carved end.
    y = p[:, 1].copy()
    old = np.hypot(p[:, 0], p[:, 2])
    radius = np.interp(y, [.21, .5, 1.3, 2.45, 3.2, 3.95],
                       [.182, .179, .172, .166, .174, .169])
    factor = np.minimum(.46, radius / np.maximum(old, .01))
    p[:, ::2] *= factor[:, None]
    p[:, 1] = np.interp(y, [.21, .52, 2.62, 3.14, 3.95], [.14, .31, 1.65, 1.94, 2.255])
    n, occlusion = relief(p, t)
    u, h, w = p.T
    shade = .86 * np.interp(h, [.14, .31, .48, .92, 1.55, 1.8, 2.02, 2.26],
                      [.48, .72, .89, .99, .88, .61, .65, .93]) * (1 - occlusion)
    uv = np.column_stack(((u + w) * 1.48, h * .61))
    for end in SIDES:
        for side in SIDES:
            sign = np.array([end, 1, side])
            at = np.array([end * span.anchor, 0, side * POST])
            tris = t if end == side else t[:, ::-1]
            c.push("Posts", "Pine", p * sign + at, uv, shade[:, None] * np.ones(3), tris, n * sign)
            # Carry the west outer corners down to the steep side of the bank.
            base = -1.95 if span is WEST and end < 0 else -.74
            c.stone("Piers", at[0], at[2], base, .72, .66, .05 - base)
            c.stone("Piers", at[0], at[2], .05, .61, .58, .117)
            ferrule(at, [(.144,.195),(.18,.211),(.215,.211),(.236,.184)], .52)
            ferrule(at, [(2.002,.175),(2.043,.193),(2.062,.193),(2.068,.17)], .52)
            ferrule(at, [(2.059,.166),(2.091,.211),(2.132,.211),(2.155,.171)], .91)
            # Strand ends cross under the last turns. Pin both ends of the hitch.
            for level, rad, turns in [(.33,.19,3),(.64,.185,2),(CROWN,.179,4)]:
                angle = np.linspace(0, turns * math.tau, turns * 18 + 1)
                # Tuck the free ends into the timber, behind the standing part.
                reach = np.full_like(angle, rad)
                reach[[0,-1]] -= .061
                coil = np.column_stack((reach * np.cos(angle), level + .039 * (angle/math.tau - turns/2),
                                        reach * np.sin(angle)))
                c.tube("Bindings", "Maru", coil * sign + at, .021, .81, 7)
            c.tube("Bindings", "Pine", [at + [0,1.768,-.216], at + [0,1.768,.216]],
                   .039, .58, 8, soft=False)
            # Terminate each stay visibly in a low granite anchor. Keep the peg
            # and its socket outside the approach, including the projecting toes.
            foot = np.array([end * (span.half + 1.12), span.stays[int(end > 0)], side * 2.17])
            c.stone("Piers", foot[0], foot[2], foot[1] - 1.04, .60, .59, 1.00)
            socket = foot - c.Y * .08
            ferrule(socket, [(0.,.102),(.045,.127),(.136,.117),(.158,.088)], .54)
            stay = np.linspace(at + c.Y * CROWN, foot, 52)
            hawser(stay, .055)
            for knot in (6, 43):
                c.tube("Bindings", "Pine", stay[knot:knot+3], .063, .51, 10)


def plank_surface(x, span):
    # The start of the east crossing crowns 19 mm above the chord at its outer corner.
    # Run out the extra timber thickness before the first suspended bay.
    t = np.clip((x + span.half - .62) / 1.86, 0., 1.)
    return deck(x, span) + span.lift * (1. - t * t * (3. - 2. * t))


def thresholds(end_widths, span):
    """Chamfered pine sills follow the 1:2 approach ramps in Solids._toe.
    Dress both cheeks under the boards, down into solid ground at the cliff rim.
    """
    for end in SIDES:
        rise = plank_surface(end * span.half, span)
        slope = .5 + end * span.rise / span.length
        # Hide the tongue inside the last board, meeting its cheeks exactly at
        # the crest. Only flare out to the full sill width down the ramp.
        d = end_widths[end]
        sections = [(-.076, 1.60, rise-.038), (0., d, rise-.012),
                    (.028, d, rise-.028*slope), (.72, 1.65, rise-.72*slope)]
        centers, profiles = [], []
        for dx, width, top in sections[::end]:
            bottom = -.19 - max(dx, 0.) * slope
            centers.append([end * (span.half+dx), 0, 0])
            profiles.append([(-width, bottom), (width, bottom), (width, top), (-width, top)])
        c.path("Sill", "Maru", centers, profiles, .67, scale=.54)
        for side in SIDES:
            # One continuous footing under the board ends and the first bearer.
            c.stone("Piers", end * (span.half-.81), side*1.41, -.71, 2.06, .55, .60)


def boards(v, span):
    """Read the board spacing and dressed edge from the centre of the sculpt.
    Cut each plank to the local slope, retaining individual widths and rounded ends.
    """
    x, y, z = v.T
    mask = (abs(x) < .157) & (abs(z) < .032) & (y < -.055) & (y > -.083)
    # Pairs of close vertical end grain surfaces form the valleys between planks.
    weight, edge = np.histogram(x[mask], bins=160, range=(-.16, .16))
    steps = edge[find_peaks(weight, distance=9, prominence=24)[0]]
    widths = np.diff(steps)
    widths = widths[(widths > .016) & (widths < .028)]
    assert len(widths) >= 5
    # Width measured along X; scale the centre boards to the actual 3.2 m passage.
    count = round(span.length / (np.median(widths) * 20))
    widths = np.resize(widths, count)
    widths *= span.length / widths.sum()
    left = -span.half
    end_widths = {}
    for i, width in enumerate(widths):
        x = left + width * .5
        a = width * .5
        h = c.rnd(.165, .20)
        d = c.rnd(1.675, 1.735)
        # Stop the end boards short of the post stones, outside the 3.2 m path.
        if abs(x) > span.anchor - .66:
            d = 1.617 + .25 * (d - 1.675)
        if i == 0 or i == len(widths) - 1:
            end_widths[-1 if i == 0 else 1] = d
        bevel = .014
        s0 = .012 if x - a < -span.half + 2.45 else .026
        s1 = .012 if x + a < -span.half + 2.45 else .026
        profile = [(-a, -s0), (-a, -h+.025), (-a+.024, -h), (a-.024, -h),
                   (a, -h+.025), (a, -s1), (a-bevel, 0), (-a+bevel, 0)]
        profile = [(dx, y + (plank_surface(x + dx, span) if y >= -.026 else deck(x + dx, span)))
                   for dx, y in profile]
        c.path("Deck", "Maru", [[x, 0, -d], [x, 0, d]], profile, c.rnd(.68, .87), scale=.54)
        left += width
    # Continuous wooden backing just below the chamfers seals the joins, even
    # after vertex quantisation in Godot. It cannot change the gameplay shape.
    xs = np.linspace(-span.half+.008, span.half-.008, 161)
    c.path("Deck", "Maru", np.column_stack((xs, deck(xs, span), xs * 0)),
           [(-1.61,-.134),(1.61,-.134),(1.61,-.035),(-1.61,-.035)], .57)
    print(len(widths), "boards; width range", widths.min(), widths.max())
    return end_widths


def lead(x, span):
    """Fair both lines into the post below the lashing, up to the first hanger."""
    t = np.clip((span.anchor - np.abs(x)) / (2. * span.anchor / span.bays), 0., 1.)
    return CABLE + (POST - CABLE) * (1. - t) ** 2


def hangers(span):
    """A twisted hand rope, lower guard rope and a pair of load-bearing cables."""
    spacing = np.linspace(-span.anchor, span.anchor, span.bays+1)
    xs = np.linspace(-span.anchor, span.anchor, span.bays*4+1)
    crest = 1.12 - span.sag
    x = np.linspace(-span.anchor, span.anchor, span.bays*20+1)
    u2 = (x / span.anchor) ** 2
    # Easing the deck onto the banks makes a pure parabola pinch the rails.
    # This quartic keeps both end knots and the centre, with positive curvature.
    y = crest + (CROWN - crest) * u2 + u2 * (1. - u2)
    slope = np.gradient(y, x)
    clearance = y - deck(x, span)
    if np.min(clearance) < 1. or np.any(np.diff(slope) <= 0):
        raise ValueError("Hand rope too low or kinked near the abutments")
    # Follow the deck continuously between ties, rising only toward the end hitches.
    base = deck(xs, span)
    rail = base + .54 + .10 * (xs/span.anchor)**4
    gap = rail - base
    if np.min(y[::5] - rail) < .40 or np.min(gap) < .45:
        raise ValueError("Lower rope overlaps the walkway or hand line")
    if np.any(np.diff(gap) * np.sign(xs[1:] + xs[:-1]) < -1e-8):
        raise ValueError("Lower rope dips between ties relative to the deck")
    for side in SIDES:
        z = CABLE * side
        c.tube("Beams", "Pine", np.column_stack((xs, base-.342, xs*0+1.41*side)),
               .107, .64, 10)
        c.tube("Beams", "Maru", np.column_stack((xs, base+.033, xs*0+1.682*side)),
               .06, .69, 8)
        hawser(np.column_stack((x, y, side * lead(x, span))), .072)
        c.tube("Ropes", "Maru", np.column_stack((xs, rail, side * lead(xs, span))), .03, .70, 7)
        for i, pos in enumerate(spacing[1:-1], 1):
            top, mid, foot = y[i*20], rail[i*4], base[i*4]
            c.tube("Ropes", "Maru", [[pos, foot-.25, z], [pos, top, z]], .026, .69, 7, up=X)
            # Bind to the tilted handrail, lower rope and projecting crossbeam.
            for center, r in [(top,.083),(mid,.043),(foot-.21,.059)]:
                tilt = slope[i*20] if center == top else (base[i*4+1] - base[i*4-1]) / (xs[1]-xs[0]) * .5
                tie = np.array([.056, tilt*.056, 0])
                point = np.array([pos, center, z])
                c.tube("Bindings", "Pine", [point-tie,point+tie], r, .52, 8)
            c.tube("Bindings", "Maru", [[pos, top-.164, z], [pos, top-.057, z]], .043, .83, 8, up=X)
    for pos in spacing:
        c.beam("Beams", "Pine", [pos, deck(pos, span)-.236, 0], [.174, .173, 3.78], c.rnd(.68, .84))
    for end in SIDES:
        c.tube("Beams", "Pine", [[end*span.anchor, -.31, -2.01], [end*span.anchor, -.31, 2.01]],
               .19, .8, 12, soft=False)
        for i in range(-1, 2):
            c.stone("Piers", end * (span.half-.79), .90*i, -.76, 2.05, 1.08, .64)


def check_closed(candidate):
    """Check the file after float32 export, welding positions across UVs and hard edges."""
    doc, load, _ = _glb(candidate.read_bytes())
    for mesh in doc["meshes"]:
        for surface in mesh["primitives"]:
            positions = load(surface["attributes"]["POSITION"])
            v, weld = np.unique(positions, axis=0, return_inverse=True)
            t = weld[load(surface["indices"]).ravel()].reshape(-1, 3)
            a, b, d = v[t].transpose(1, 0, 2)
            area = np.linalg.norm(np.cross(b - a, d - a), axis=1)
            sides = t[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
            _, counts = np.unique(np.sort(sides, axis=1), axis=0, return_counts=True)
            if (area <= 1e-9).any() or (counts != 2).any() or len(np.unique(sides, axis=0)) != len(sides):
                raise ValueError(f"{mesh['name']}: collapsed face, open seam or duplicate directed edge")


def build(source, dest, span=EAST):
    random.seed(318)
    c.groups.clear()
    v, f = read_sculpt(source, SOURCE)
    post(v, f, span)
    end_widths = boards(v, span)
    hangers(span)
    thresholds(end_widths, span)
    with TemporaryDirectory(dir=dest.parent) as tmp:
        candidate = Path(tmp) / dest.name
        c.write(candidate, True, scene="Gureum", generator=f"Saejae / Garangipgol {span.name} bridge",
                palette=["Pine", "Maru", "Granite"])
        check_closed(candidate)
        candidate.replace(dest)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--west", action="store_true", help="fit k_l1 instead of k_l2")
    args = cli.parse_args()
    build(args.source, args.output, WEST if args.west else EAST)
