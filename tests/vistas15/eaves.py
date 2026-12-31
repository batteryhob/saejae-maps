"""Check all shipped tiled roofs before Godot import. Requires NumPy.

Only the GLB 2.0 layout produced by our building exporters is supported: flat
Y-up scene, origin centered in XZ, scale/translation only, one embedded buffer,
tightly packed attributes, indexed triangles in construction order. Each Maksae
has three ten-sided pieces, each RafterEnds has two (outer disk first). Each
piece has 36 triangles. Revisit sampling if the exporter changes this layout.

Checks geometric occlusion by Giwa materials and Eaves, not shader outlines.
"""

import argparse
import hashlib
import json
import struct
from collections import Counter
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
# Number of nodes, tile caps, exposed rafter ends per X side and per Z side.
ROOFS = {
    "jeongja/jeongja.glb": (24, 108, 13, 15),
    "gwan/ilju.glb": (19, 62, 0, 16),
    "gwan/summit.glb": (26, 296, 24, 52),
    "gwan/gwan.glb": (26, 140, 12, 24),
    "seonghwang/shrine.glb": (15, 22, 0, 10),
}
# Approved embedded pavilion JPEGs. Pin the source too, so a bad shared
# re-export cannot make all three assets appear to match each other.
PIGMENTS = {
    "Pine": "1a5a51740a88a8e5e8acb42f35d1b0d833af4802f48656f10d121b0f41bbbe1b",
    "Maru": "186401184c89feacca8cc418d49b9260cac5130a37ea70bcf7af6a8d16db9593",
    "Giwa": "07a2c06cdaf46c757d953327660214b7c6d988172f8ea678a1b54ab3540d0193",
    "Granite": "28d72994f5ed1e2223d369f1d33e0e274f4d4341487bf693b220f56e37b5759d",
    "Celadon": "60ee6090bd3815731c191882a65263ea2b97f0597926d4cd0802400ea48103de",
}
ANGLES = (0, -15)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read_glb(path):
    data = path.read_bytes()
    magic, version, length, size, kind = struct.unpack_from("<4sIII4s", data)
    require(
        (magic, version, length, kind) == (b"glTF", 2, len(data), b"JSON"), "GLB header"
    )
    doc = json.loads(data[20 : 20 + size])
    binary = memoryview(data)[28 + size :]
    require(
        struct.unpack_from("<I4s", data, 20 + size) == (len(binary), b"BIN\0"),
        "BIN chunk",
    )

    def view(index):
        v = doc["bufferViews"][index]
        require(v["buffer"] == 0 and "byteStride" not in v, "unsupported buffer layout")
        start = v.get("byteOffset", 0)
        return binary[start : start + v["byteLength"]]

    def array(index, shape):
        a = doc["accessors"][index]
        require(
            a["type"] == shape and "sparse" not in a and a["count"] > 0,
            "accessor layout",
        )
        dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
        require((shape == "SCALAR") == (dtype != "<f4"), "index/attribute type")
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[shape]
        values = np.frombuffer(
            view(a["bufferView"]), dtype, a["count"] * width, a.get("byteOffset", 0)
        )
        require(np.isfinite(values).all(), "non-finite attribute")
        return values.reshape(-1, width)

    pigments = {}
    for material in doc["materials"]:
        name = material["name"]
        index = material["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        image = doc["images"][doc["textures"][index]["source"]]
        require(
            name == image["name"] and name not in pigments, f"texture binding {name}"
        )
        pigments[name] = hashlib.sha256(view(image["bufferView"])).hexdigest()

    parts = {}
    for index in doc["scenes"][doc["scene"]]["nodes"]:
        node = doc["nodes"][index]
        name = node["name"]
        require(
            node.keys() <= {"mesh", "name", "scale", "translation"},
            f"node layout {name}",
        )
        require(name not in parts, f"duplicate node {name}")
        parts[name] = {}
        for p in doc["meshes"][node["mesh"]]["primitives"]:
            material = doc["materials"][p["material"]]["name"]
            require(
                p.get("mode", 4) == 4 and material not in parts[name],
                f"primitive {name}",
            )
            attrs = p["attributes"]
            v = array(attrs["POSITION"], "VEC3").astype(float)
            for attr in ("NORMAL", "TEXCOORD_0", "COLOR_0"):
                values = array(attrs[attr], "VEC2" if attr == "TEXCOORD_0" else "VEC3")
                require(len(values) == len(v), f"{name} {attr} length")
            v = v * node.get("scale", 1) + node.get("translation", 0)
            indices = array(p["indices"], "SCALAR").reshape(-1, 3)
            parts[name][material] = v[indices]
    return parts, pigments


def blocked(triangles, points, direction):
    """Two-sided Möller–Trumbore test. Only intersections in front count."""
    a, b, c = triangles.transpose(1, 0, 2)
    u, v = b - a, c - a
    h = np.cross(direction, v)
    det = (u * h).sum(1)
    keep = np.abs(det) > 1e-12
    offset = points[:, None] - a[keep]
    q = np.cross(offset, u[keep])
    x = (offset * h[keep]).sum(2) / det[keep]
    y = (q @ direction) / det[keep]
    t = (q * v[keep]).sum(2) / det[keep]
    return ((x >= -1e-9) & (y >= -1e-9) & (x + y <= 1 + 1e-9) & (t > 1e-6)).any(1)


def check(parts, pigments, spec):
    nodes, caps, x_count, z_count = spec
    expect = {"Pine", "Maru", "Giwa"} if spec == ROOFS["seonghwang/shrine.glb"] else set(PIGMENTS)
    require(set(pigments) == expect, f"palette {list(pigments)}")
    for name in expect:
        require(pigments[name] == PIGMENTS[name], f"pigment {name}")
    require(len(parts) == nodes, f"node count {len(parts)} != {nodes}")
    for name in ("Maksae", "Giwa", "Pantiles", "Fascia", "Ridges"):
        require(set(parts[name]) == {"Giwa"}, f"tile material {name}")
    require(
        set(parts["RafterEnds"]) == {"Maru"} and set(parts["Rafters"]) == {"Pine"},
        "rafter material",
    )
    require(len(parts["Maksae"]["Giwa"]) == caps * 3 * 36, f"Maksae expected {caps}")
    ends = parts["RafterEnds"]["Maru"]
    require(len(ends) == 2 * (x_count + z_count) * 2 * 36, "RafterEnds count")
    opaque = np.vstack(
        [
            tri
            for node, groups in parts.items()
            for mat, tri in groups.items()
            if mat == "Giwa" or node == "Eaves"
        ]
    )
    lo, hi = opaque.min(1), opaque.max(1)
    sides = Counter()
    samples = 0
    for i, disk in enumerate(ends.reshape(-1, 2, 36, 3, 3)[:, 0]):
        vertices = np.unique(disk.reshape(-1, 3), axis=0)
        axis = np.argmin(np.ptp(vertices, axis=0))
        sign = np.sign(vertices[:, axis].mean())
        require(axis != 1 and sign != 0 and len(vertices) == 20, f"disk layout {i}")
        side = ("+" if sign > 0 else "-") + "XYZ"[axis]
        sides[side] += 1
        normal = np.eye(3)[axis] * sign
        depth = vertices @ normal
        end = vertices[depth.max() - depth < 1e-5]
        require(len(end) == 10, f"disk face {i}")
        center = end.mean(0)
        points = np.vstack((center, center + 0.8 * (end - center)))
        # Rays point outward and never upward. Keep a conservative lateral slab.
        lateral = 2 - axis
        front = hi[:, axis] >= center[axis] if sign > 0 else lo[:, axis] <= center[axis]
        local = opaque[
            front
            & (lo[:, 1] <= end[:, 1].max())
            & (lo[:, lateral] <= end[:, lateral].max())
            & (hi[:, lateral] >= end[:, lateral].min())
        ]
        for angle in ANGLES:
            direction = normal + [0, np.tan(np.deg2rad(angle)), 0]
            hits = blocked(local, points, direction)
            require(
                not hits.any(),
                f"occluded RafterEnds[{i}] {side} {angle}deg {hits.sum()}/11",
            )
            samples += len(points)
    expected = Counter({"+X": x_count, "-X": x_count, "+Z": z_count, "-Z": z_count})
    require(sides == +expected, f"directions {sides} != {expected}")
    print(
        f"nodes={nodes} pigments={len(pigments)} Maksae={caps} RafterEnds={dict(sides)} "
        f"angles={ANGLES} blocked=0/{samples}"
    )
    return samples


def negative_cases(parts, pigments, spec):
    """Mutate loaded data only. Slide a copy of the first disk over its face."""
    caps = parts["Maksae"]["Giwa"]
    disk = parts["RafterEnds"]["Maru"][:36]
    mask = disk + [0, 0, np.sign(disk[..., 2].mean()) * 0.04]
    cases = [
        ("Maksae", dict(parts, Maksae={"Giwa": caps[:-108]}), pigments),
        ("pigment Giwa", parts, dict(pigments, Giwa=pigments["Maru"])),
        ("occluded", dict(parts, Eaves={"Maru": mask}), pigments),
    ]
    for reason, changed, palette in cases:
        try:
            check(changed, palette, spec)
        except ValueError as exc:
            require(str(exc).startswith(reason), f"unexpected rejection {exc}")
            print("rejected", exc)
        else:
            raise AssertionError(f"accepted {reason}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--negative",
        action="store_true",
        help="Test missing tile caps, wrong pigment and obscured rafters on every roof",
    )
    args = parser.parse_args()
    total = 0
    for path, spec in ROOFS.items():
        print(path, end=" ", flush=True)
        parts, pigments = read_glb(ROOT / path)
        total += check(parts, pigments, spec)
        if args.negative:
            negative_cases(parts, pigments, spec)
    print("eaves clear samples", total)
