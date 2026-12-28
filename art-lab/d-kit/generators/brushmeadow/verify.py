"""Check procedural geometry contracts before opening an imported D project."""

import hashlib

import numpy as np
from meadow import (
    AZ_FLOWER,
    BARK,
    CULM,
    JOBS,
    PINK,
    PLUME,
    STEM,
    TUBE,
    WHITE,
    YELLOW,
    Mesh,
)


def validate(name, model):
    """Check all role bands and all attachments that must bend together."""
    vertices = np.asarray(model.v, dtype=np.float32)
    assert vertices.shape[1] == 12 and np.isfinite(vertices).all()
    xyz, normals = vertices[:, :3], vertices[:, 3:6]
    u, band = vertices[:, 6], vertices[:, 7]
    tag = np.floor(band).astype(int)
    t = (band - tag - 0.065) / 0.87
    assert np.min(np.linalg.norm(normals, axis=1)) > 0.998
    assert u.min() >= 0 and u.max() <= 1
    assert t.min() > -1e-5 and t.max() < 1.00001
    assert vertices[:, 8:].min() >= 0.0 and vertices[:, 8:].max() <= 1.0
    assert np.min(xyz[:, 1]) < 0 and np.max(xyz[:, 1]) > 0
    faces = np.array(model.f, dtype=np.int32).reshape(-1, 3)
    assert 0 <= faces.min() and faces.max() < len(vertices)
    assert np.ptp(tag[faces], axis=1).max() == 0
    points = xyz[faces]
    sides = points[:, 1:] - points[:, :1]
    area2 = np.linalg.norm(np.cross(sides[:, 0], sides[:, 1]), axis=1)
    assert area2.min() > 1e-9

    def tips(stem):
        selected = (tag == stem) & np.isclose(t, 1) & ~np.isclose(u, 0.5)
        return xyz[selected].reshape(-1, 2, 3).mean(axis=1)

    if name == "silver":
        # A plume begins on the terminal ring of each upright cane.
        base = xyz[(tag == PLUME) & (vertices[:, 11] == 0)]
        foot = base.reshape(-1, 2, 3).mean(axis=1)
        support = tips(CULM)
    elif name in ("flower", "yellow"):
        foot = xyz[np.isin(tag, [PINK, WHITE, YELLOW]) & (t < 0.15)]
        support = tips(STEM)
    elif name == "azalea":
        expected = TUBE if model.variant == 1 else AZ_FLOWER
        foot = xyz[(tag == expected) & (t < 0.15)]
        support = tips(BARK)
    else:
        return xyz, faces
    foot = np.unique(foot, axis=0)
    assert len(foot) > 0 and len(support) > 0
    gap = np.linalg.norm(foot[:, None, :] - support[None, :, :], axis=2)
    assert gap.min(axis=1).max() < 1e-5
    return xyz, faces


def main():
    fingerprints = set()
    totals = np.zeros(3, dtype=int)
    for name, make in JOBS.items():
        for variant in range(3):
            previous = None
            for lod in range(3):
                model = Mesh(lod, variant)
                make(model)
                points, faces = validate(name, model)
                fingerprint = hashlib.sha256(points.tobytes() + faces.tobytes()).digest()
                assert fingerprint not in fingerprints
                fingerprints.add(fingerprint)
                if previous is not None:
                    assert len(faces) < previous
                previous = len(faces)
                totals[lod] += len(faces)
    print(f"{len(fingerprints)} distinct meshes. Triangle totals by LOD {totals.tolist()}")


if __name__ == "__main__":
    main()
