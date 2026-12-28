"""Half-metre diffuse exposure for the five SeasonStudy hosts, baked off line.

Same world and light coordinates as d_update.masks. R is projected canopy,
G is the visual water envelope, B is exposure at grass roots, A is a close
root or stone. The existing R8 contact image remains a separate wider wash.
D retains the original site/flow layout and needs none of these new files.
"""

from pathlib import Path

import numpy as np
from scipy import ndimage as ndi

SAVE = Path(__file__).with_suffix(".gd")
STEP = .5


def _sun(x, z, terrain, cell, origin):
    # Re-evaluate the seven D horizon distances against each actual height
    # grid. The grid origin may differ from the playable corner.
    def height(a, b):
        return ndi.map_coordinates(terrain, [(b-origin[1])/cell, (a-origin[0])/cell],
                                   order=1, mode="nearest")

    y = height(x, z)
    gz, gx = np.gradient(y, STEP)
    sun = np.clip((.734+.386*gx-.559*gz)/np.sqrt(1+gx*gx+gz*gz), 0, 1)
    for r in (2, 4, 8, 14, 24, 40, 65):
        sky = (height(x-.386*r, z+.559*r)-y)/r
        sun *= np.clip((.86-sky)*5, .25, 1.)
    return ndi.gaussian_filter(sun, 2)


def _water(size, banks, corner):
    # Sample the width of each rendered cross section. A conservative
    # half-metre apron suppresses verge paint even on the buried outer lip.
    wet = np.zeros(size, bool)
    if not len(banks):
        return wet
    left, right = banks[:, :2], banks[:, 2:]
    width = np.linalg.norm(right-left, axis=1)
    steps = 1 + int(np.ceil(width.max()/(STEP*.35)))
    span = np.linspace(0, 1, steps, dtype="f")[:, None]
    xy = ((left[:, None] + span*(right-left)[:, None] - corner)/STEP).reshape(-1, 2)
    j, i = np.floor(xy).astype(int).T
    valid = (i >= 0) & (i < size[0]) & (j >= 0) & (j < size[1])
    wet[i[valid], j[valid]] = True
    if not wet.any():
        raise ValueError("The rendered stream missed its host rectangle")
    return ndi.binary_dilation(wet, structure=np.ones((3, 3), bool))


def _stains(x, z, poses, corner):
    canopy = np.zeros_like(x)
    roots = np.zeros_like(x)

    def stain(image, centre, axis, radii, value):
        j, i = np.floor((centre-corner)/STEP).astype(int)
        reach = int(np.ceil(max(radii)*1.32/STEP))
        area = np.s_[max(0, i-reach):i+reach+1, max(0, j-reach):j+reach+1]
        a, b = x[area]-centre[0], z[area]-centre[1]
        u = a*axis[0]+b*axis[1]
        v = b*axis[0]-a*axis[1]
        rr = (u/radii[0])**2 + (v/radii[1])**2
        np.maximum(image[area], value*np.maximum(1.-rr*.58, 0.)**1.5, out=image[area])

    for row in poses:
        # Outputs of clearance/contact.gd, after fallbacks and LOD de-dup.
        point, axis, reach, opacity, height, span = row[:2], row[2:4], row[4:6], row[6], row[7], row[8:]
        stain(roots, point, axis, reach*.56, opacity)
        if height > 0:
            # Broader crowns throw a broader mark. Project the middle of
            # the stand away from the same key as the D canopy wash.
            r = np.clip(.20*span.sum()+.067*height, .68, 4.3)
            cast = point + np.array([.386, -.559]) * height*.37
            stain(canopy, cast, (.82, .57), (r, 1.26*r), .82)
            stain(canopy, point, axis, (1.24*r, 1.24*r), .29)
    return canopy, roots


def raster(name, samples):
    raw = np.fromfile(samples, "<f4")
    if len(raw) < 11 or not np.isfinite(raw).all():
        raise ValueError(f"{name}: invalid wash survey")
    corner, rect, origin = raw[:2], raw[2:4], raw[4:6]
    w, h, cell, n, k = raw[6:11]
    w, h, n, k = map(int, (w, h, n, k))
    if (len(raw) != 11+w*h+n+k or min(w, h, cell, n, *rect) <= 0 or n % 10 or k % 4
            or bool(k) != (name in ("a", "f"))):
        raise ValueError(f"{name}: review terrain, contacts and stream mesh")
    terrain = raw[11:11+w*h].reshape(h, w)
    offset = 11+w*h
    poses = raw[offset:offset+n].reshape(-1, 10)
    banks = raw[offset+n:].reshape(-1, 4)
    size = tuple(np.rint(rect[::-1]/STEP).astype(int))
    z, x = np.indices(size, dtype="f") * STEP + STEP*.5
    x += corner[0]
    z += corner[1]
    canopy, roots = _stains(x, z, poses, corner)
    wet = _water(size, banks, corner)
    sun = _sun(x, z, terrain, cell, origin)
    # A single blue-channel vertex read in both the summer and frost
    # wrappers sees the terrain horizon and the canopy over that tuft.
    exposure = sun*(1.-.73*canopy)*(1.-.22*roots)
    if not (canopy.any() and roots.any() and np.ptp(exposure) > .25):
        raise ValueError(f"{name}: empty or flat light field")
    channels = np.dstack((canopy, wet, exposure, roots))
    return (np.clip(channels, 0., 1.)*255.+.5).astype("u1")


def save(name, samples, destination, project, home, godot):
    rgba = raster(name, samples)
    h, w, _ = rgba.shape
    binary = samples.with_suffix(".rgba")
    rgba.tofile(binary)
    godot(project, home, "--script", SAVE, "--", binary, w, h, destination)
    if not destination.is_file() or not destination.stat().st_size:
        raise ValueError(f"{name}: missing wash image")
    print(f"WASH {name} {w}x{h} canopy={np.count_nonzero(rgba[...,0])} "
          f"wet={np.count_nonzero(rgba[...,1])} roots={np.count_nonzero(rgba[...,3])}", flush=True)
