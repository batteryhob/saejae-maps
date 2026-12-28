"""Cross-check procedural and loaded Godot mesh statistics, write a Korean CSV."""

import csv
import json
import sys
from pathlib import Path

NAMES = {
    "rockfern": "바위손·부처손형",
    "clubmat": "구실사리형",
    "hosta": "비비추형",
    "rhodo": "꼬리진달래형",
    "daylily": "원추리형",
}


def report(geometry_file, loaded_file, out):
    src = json.loads(geometry_file.read_text())
    loaded = json.loads(loaded_file.read_text())
    keys = [f"{key}_{lod}_{vary}" for key in NAMES for lod in range(2) for vary in range(3)]
    assert set(src) == set(loaded) == set(keys)
    assert len({src[k]["shape"] for k in keys}) == len(keys)
    assert len({loaded[k]["sha256"] for k in keys}) == len(keys)
    with out.open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(
            [
                "종류",
                "관리 키",
                "변주",
                "LOD",
                "삼각형",
                "정점",
                "표면",
                "가로 m",
                "지상 높이 m",
                "깊이 m",
                "재질",
                "리소스",
                "SHA256",
            ]
        )
        for key in keys:
            name, lod, v = key.split("_")
            a, b = src[key], loaded[key]
            for field in ("triangles", "vertices", "roles"):
                assert a[field] == b[field], (key, field)
            assert all(
                abs(q - z) < 0.00015
                for q, z in zip(a["width_height_depth_m"], b["width_height_depth_m"], strict=True)
            )
            assert abs(a["top_m"] - b["top_m"]) < 0.00015
            assert b["surfaces"] == 1 and b["material"] == "res://plants/blade.tres"
            if lod == "1":
                assert b["triangles"] < loaded[f"{name}_0_{v}"]["triangles"]
            x, _, z = b["width_height_depth_m"]
            writer.writerow(
                [
                    NAMES[name],
                    name,
                    v,
                    lod,
                    b["triangles"],
                    b["vertices"],
                    b["surfaces"],
                    round(x, 4),
                    round(b["top_m"], 4),
                    round(z, 4),
                    b["material"],
                    b["path"],
                    b["sha256"],
                ]
            )
    for name in NAMES:
        totals = [
            sum(loaded[f"{name}_{lod}_{v}"]["triangles"] for v in range(3)) for lod in range(2)
        ]
        print(name, *totals)
    print("Verified 30 distinct D resources")


if __name__ == "__main__":
    report(*map(Path, sys.argv[1:]))
