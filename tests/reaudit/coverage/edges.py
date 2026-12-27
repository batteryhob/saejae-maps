"""Measure horizontal centre-to-centre offsets of sampled cells outside the survey."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from grid import reference, read, require


def offsets(folder, survey, report, flag):
    require(survey["runtime"] == report["runtime"] and survey["cell_m"] == report["cell_m"],
            "격자와 주행의 실행본 또는 축척이 다릅니다.")
    result = {}
    cell = report["cell_m"]
    for k, row in report["fields"].items():
        raw = (folder/(k+".bin")).read_bytes()
        width, depth = row["size"]
        require(hashlib.sha256(raw).hexdigest() == row["grid_sha256"] == survey["fields"][k]["grid_sha256"]
                and width*depth == len(raw), k+" 격자 지문 또는 크기가 다릅니다.")
        reached = {i for i, mask in enumerate(raw) if mask & flag}
        contact = {i for first, length in row["touched_rle"] for i in range(first, first+length)}
        outside = contact-reached
        require(len(outside) == row["outside_reached"] and all(0 <= i < len(raw) for i in outside),
                k+" 외곽 표본 수 또는 인덱스 불일치")
        ox, oz = row["origin_xz"]
        entries = []
        for i in sorted(outside):
            x, z = i%width, i//width
            d2, neighbour = min(((j%width-x)**2+(j//width-z)**2, j) for j in reached)
            entries.append(dict(index=i, nearest=neighbour, x=ox+cell*(x+.5), z=oz+cell*(z+.5),
                                gap_m=round(cell*math.sqrt(d2),3), neighbour_8=d2<=2))
        result[k] = dict(outside=len(outside), adjacent=sum(v["neighbour_8"] for v in entries),
                         max_m=max((v["gap_m"] for v in entries), default=0), cells=entries)
    return dict(runtime=report["runtime"], cell_m=cell, fields=result)


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source", type=Path, default=Path.cwd())
    p.add_argument("--survey", type=Path)
    p.add_argument("--grid", type=Path, required=True)
    p.add_argument("--report", type=Path, required=True)
    a=p.parse_args()
    space, survey=reference(a.source.resolve(), a.survey)
    print(json.dumps(offsets(a.grid,survey,read(a.report),space.REACHED),indent=2))
