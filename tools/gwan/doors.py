"""Fit the unpainted Higgsfield doors to the two elevations of the existing passage.

Measurements in the local frame (-Z,Y,X) of 3dc0665c-1261-4617-8ff0-4e34d2582906.
The source is a single fused mesh with feet. Retopologise the panels on separate
pintles, keeping the arc nail pattern, ironwork and ring centres from the relief.
"""
import argparse
import json
import struct
from pathlib import Path
from math import sin, cos, pi, sqrt

from common import X, Y, Z, beam, face, groups, np, push, random, rnd, tube, vec, write
from stone import RADIUS, RISE, SPRING

# Polar samples of the bosses and least-squares fit to the ring on both sides.
NAILS = [.043, .230, .388, .574, .736, .895, 1.079, 1.257, 1.433]
RING_X, RING_Y, RING_R = .09267, -.01927, .05663
HALF = .371
PIN = 5.76
WOOD, IRON, BRASS = "Pine", "Giwa", "Maru"


def check_reference(file):
    """Optional independent remeasurement of the original untextured Tripo output."""
    b = file.read_bytes()
    size = struct.unpack_from("<I", b, 12)[0]
    doc = json.loads(b[20:20 + size])
    attr = doc["meshes"][0]["primitives"][0]["attributes"]
    pos = doc["accessors"][attr["POSITION"]]
    buf = doc["bufferViews"][pos["bufferView"]]
    off = 28 + size + buf.get("byteOffset", 0) + pos.get("byteOffset", 0)
    z, y, x = np.frombuffer(b, "<f4", pos["count"] * 3, off).reshape(-1, 3).T
    x = abs(x)
    top = (y > .128) & (z > .060)
    angles = np.sort(np.arctan2(x[top], y[top] - .11))
    bosses = [a.mean() for a in np.split(angles, np.where(np.diff(angles) > .04)[0] + 1)]
    ring = (y < .04) & (y > -.09) & (x < .20) & (z > .028)
    u, v = x[ring], y[ring]
    a, d, k = np.linalg.lstsq(np.c_[2*u, 2*v, np.ones(len(u))], u*u + v*v, rcond=None)[0]
    assert np.allclose(bosses, NAILS, atol=.001)
    assert np.allclose([a, d, sqrt(k+a*a+d*d)], [RING_X, RING_Y, RING_R], atol=.0001)


def top(x):
    return SPRING + .08 + RISE * sqrt(1 - (x / RADIUS)**2)


def plank(node, a, b, floor):
    # Vertical cut boards with a dark continuous back, not an alpha cutout.
    bevel = .037
    steps = [a, a + bevel, (a+b)/2, b - bevel, b]
    paint = rnd(.67, .93)
    front = [vec(x, floor, z) for x, z in zip(steps, [-.045, 0, 0, 0, -.045])]
    back = [vec(a, floor, -.218), vec((a+b)/2, floor, -.218), vec(b, floor, -.218)]

    def end(p):
        return vec(p[0], top(p[0]), p[2])

    uv = [rnd(0, 1), rnd(0, 1)]
    for i, (p, q) in enumerate(zip(front, front[1:])):
        tone = paint * [.56, 1, 1, .78][i]
        face(node, WOOD, [p, q, end(q), end(p)], tone, axis=1, meter=.78,
             offset=[uv[0] + (p[0] - a)/2.67, uv[1]])
    for p, q in zip(back, back[1:]):
        face(node, WOOD, [q, p, end(p), end(q)], paint * .73, axis=1)
    for p, q in [(back[0], front[0]), (front[-1], back[-1])]:
        face(node, WOOD, [p, q, end(q), end(p)], .4, axis=1)
    face(node, WOOD, [end(p) for p in front + back[::-1]], paint)
    face(node, WOOD, [back[0], back[-1], front[-1], front[0]], .45)


def boss(node, x, y, z, radius):
    # Hammered iron, domed by two bevels. A thin warm edge catches the light.
    p = vec(x, y, z)
    points = [vec(cos(a), sin(a), 0) * radius for a in np.arange(10) * pi / 5]
    for i, a in enumerate(points):
        b = points[(i+1) % len(points)]
        ring = p + Z * radius * .55
        face(node, IRON, [p+a, p+b, ring+b*.73, ring+a*.73], .69)
        face(node, IRON, [ring+a*.73, ring+b*.73, p+Z*radius*.82], .95)


def pull(node, x, y, r, hanger):
    # Scalloped backplate. The loop is now open through its centre and stands
    # clear of the timber, instead of the scan's fused, nearly flat relief.
    center = vec(x, hanger, .096)
    def petal(i):
        a = i * pi/24
        return vec(cos(a), sin(a), 0) * (.54 + .045*cos(8*a)) * r
    for i in range(48):
        p, q = petal(i), petal(i+1)
        front = center + .08*Z
        face(node, IRON, [center+p, center+q, front+q, front+p], .31)
        face(node, BRASS, [front+p, front+q, front+.88*q, front+.88*p], .66)
        face(node, IRON, [front+.88*p, front+.88*q, front], .64)
    for i in range(8):
        d = center + .72 * petal(i*6)
        boss(node, d[0], d[1], .175, .058*r)
    beam(node, IRON, [x, (hanger+y+r)*.5, .188], [.30*r, hanger-y-r+.20, .138], .62)
    boss(node, x, hanger, .255, .145*r)
    arc = np.linspace(0, 2*pi, 37)
    path = [vec(x+r*sin(t), y+r*cos(t), .221 + .029*cos(t)) for t in arc]
    tube(node, IRON, path, r*.115, .95, seg=10, up=Z)
    tube(node, BRASS, [vec(x-.17*r, y+r, .25), vec(x+.17*r, y+r, .25)], .146*r, .76)


def leaf(node, high):
    floor = 4.68 if high else .24
    edge = 5.92
    # The lower band clears the highest sampled point of the sloping road.
    low, middle, high_bar = (5.96, 6.37, 7.97) if high else (1.84, 3.08, 5.78)
    r = RING_R * (9.18 if high else 14.13)
    x = RING_X * edge / HALF
    y = (7.07 if high else 4.32)
    cuts = np.linspace(.019, edge, 9)
    for a, b in zip(cuts, cuts[1:]):
        plank(node, a, b, floor)
    height = top(edge) - floor
    beam(node, IRON, [edge-.181, floor+height*.5, .034], [.362, height, .085], .42)
    beam(node, IRON, [.086, (floor+10.20)*.5, .025], [.135, 10.20-floor, .064], .45)
    # Follow the new elliptical arch, keeping the spacing of the scan's nails.
    def arc_point(t, inset):
        return vec((RADIUS-inset)*sin(t), SPRING+.08+(RISE-inset)*cos(t), 0)
    angles = np.linspace(.0031, 1.31, 32)
    for a, b in zip(angles, angles[1:]):
        p, q = arc_point(a,.036), arc_point(b,.036)
        s, t = arc_point(a,.484), arc_point(b,.484)
        # One continuous brush direction along the curved strap.
        push(node, IRON, [s+.085*Z, t+.085*Z, q+.085*Z, p+.085*Z],
             [[0, a], [0, b], [.16, b], [.16, a]], .42, [[0, 1, 2], [0, 2, 3]])
        face(node, IRON, [s, t, t+.085*Z, s+.085*Z], .35)
        face(node, IRON, [q, p, p+.085*Z, q+.085*Z], .65)
    for angle in NAILS:
        # Keep the terminal pair on the stile at L's higher ground line.
        a = .05 + (angle-NAILS[0])/(NAILS[-1]-NAILS[0]) * (1.20 if high else 1.26)
        p = arc_point(a, .26)
        boss(node, p[0], p[1], .084, .118)
    for h in [low, middle, high_bar]:
        height = (.32 if h != middle else .15) * (.75 if high else 1.)
        width = min(edge, RADIUS*sqrt(1 - max(0, (h+.18-SPRING)/RISE)**2) - .08)
        start = .47 if h == middle else .024
        beam(node, IRON, [(width+start)*.5, h, .055], [width-start, height, .111], .41)
        # Terminate the back brace inside the hinge, including on the high pair.
        end = min(width, PIN)
        beam(node, WOOD, [(end+.036)*.5, h, -.257], [end-.036, .28, .095], .65)
        if h == middle:
            boss(node, start, h, .10, .145)
        for pin in [.029, .091, .201, .264, .342]:
            u = pin * edge/HALF
            if u < width-.12 and (h != high_bar or abs(x-u) > r*.59):
                boss(node, u, h, .107, height*.35)
    pull(node, x, y, r, high_bar)
    # Hinge origin, outer jamb beyond the back of the swinging leaf.
    for h in [low, high_bar if not high else 6.74]:
        tube(node, IRON, [vec(PIN, h-.28, .008), vec(PIN, h+.28, .008)], .144, .56, up=X)


def check_clearance():
    """Test the swept volume of each handed leaf, hardware and rear braces included."""
    from stone import RECESS_FRONT, RECESS_BACK, SOFFIT

    for name in {part for part, material in groups}:
        mesh = [block[0] for (part, mat), blocks in groups.items() if part == name for block in blocks]
        x, y, z = np.vstack(mesh).T
        if name.endswith("Left"):
            x = -x
        assert y.max() < SOFFIT - .06
        for a in np.linspace(0, 88*pi/180, 177):
            u = PIN + x*cos(a) - z*sin(a)
            w = 6.85 + x*sin(a) + z*cos(a)
            assert u.min() > .01 and u.max() < 6.1
            assert w.min() > RECESS_BACK + .02 and w.max() < RECESS_FRONT - .02


def build(out):
    groups.clear()
    out.mkdir(exist_ok=True, parents=True)
    for name in ["Right", "Left", "HighRight", "HighLeft"]:
        # Geometry has paired handedness, while UV origins are per board.
        leaf(name, name.startswith("High"))
        for (part, mat), blocks in groups.items():
            if name != part:
                continue
            for v, n, uv, color, f in blocks:
                v[:, 0] -= PIN
                if name.endswith("Left"):
                    v[:, 0] *= -1
                    n[:, 0] *= -1
                    f[:, [1,2]] = f[:, [2,1]]
    check_clearance()
    write(out / "doors-clay.glb", False)
    write(out / "doors.glb", True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    cli.add_argument("--reference", type=Path)
    args = cli.parse_args()
    if args.reference:
        check_reference(args.reference)
    random.seed(784)
    build(args.output)
