"""J–O의 식재를 전후로 견준다. 두 프로젝트의 표와 dense.py가 남긴 지면 격자만 읽는다.

python3 tools/woodland/j_o/measure.py --before <앞 프로젝트> --after <뒤 프로젝트> --work <dense.py의 --out> [--json 파일]

시야 좌표는 docs/nature/checks/gl-sight.json의 첫 발자리다. 보이는 나무는 눈(발 위 2.2 m)에서 수관(밑동 위 6 m)까지 산이 막지 않는 것이다.
전경은 16 m 안의 보충 포기, 중경은 8~45 m, 원경은 45~250 m의 보이는 성목, 빈 방위는 120 m 안에 보이는 성목이 없는 30도 부채꼴의 수(12 가운데)다.
실행 중에 나는 풀밭과 관목 담당의 관목은 세지 않는다.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
from statistics import median

import numpy as np


def read(path):
    return json.loads(Path(path).read_text())


class Ground:
    """contact.res.samples의 머리말과 높이. contact.gd의 _samples()와 같은 차례다."""

    def __init__(self, path):
        raw = np.fromfile(path, "<f4")
        self.x, self.z, nx, nz, self.cell = raw[4], raw[5], int(raw[6]), int(raw[7]), raw[8]
        self.y = raw[11:11 + nx * nz].reshape(nz, nx)

    def height(self, x, z):
        gx = np.clip((x - self.x) / self.cell, 0, self.y.shape[1] - 1.001)
        gz = np.clip((z - self.z) / self.cell, 0, self.y.shape[0] - 1.001)
        i, j = gx.astype(int), gz.astype(int)
        u, v = gx - i, gz - j
        y = self.y
        return (y[j, i] * (1 - u) + y[j, i + 1] * u) * (1 - v) + (y[j + 1, i] * (1 - u) + y[j + 1, i + 1] * u) * v

    def seen(self, at, to):
        eye = self.height(*[np.array([v]) for v in at])[0] + 2.2
        top = self.height(to[:, 0], to[:, 1]) + 6
        t = np.linspace(.03, .97, 72)[None, :]
        x = at[0] + (to[:, :1] - at[0]) * t
        z = at[1] + (to[:, 1:2] - at[1]) * t
        return (self.height(x, z) <= eye + (top[:, None] - eye) * t).all(1)


def table(root, m):
    trees = read(root / "art" / m / "siting.json")["trees"]
    edge = read(root / "art/shared/edge" / f"{m}.json")
    return trees, edge["young"], edge["herbs"]


def look(ground, sites, trees, herbs):
    roots = np.array([r[1:3] for r in trees], float)
    low = np.array([[r[1], r[3]] for r in herbs], float)
    rows = []
    for at in sites:
        d = np.hypot(*(roots - at).T)
        far = d < 250
        clear = np.zeros(len(roots), bool)
        clear[far] = ground.seen(at, roots[far])
        way = np.degrees(np.arctan2(*(roots - at).T[::-1])) % 360
        full = {int(a // 30) for a in way[clear & (d < 120)]}
        rows.append(dict(near=int((np.hypot(*(low - at).T) < 16).sum()), adults30=int((d <= 30).sum()),
                         mid=int((clear & (d >= 8) & (d < 45)).sum()), far=int((clear & (d >= 45)).sum()), blank=12 - len(full)))
    return rows


def kinds(rows):
    return dict(sorted(Counter(r[0].split("_")[0] for r in rows).items()))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--before", type=Path, required=True)
    parser.add_argument("--after", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--sight", type=Path, default=Path(__file__).resolve().parents[3] / "docs/nature/checks/gl-sight.json")
    parser.add_argument("--json", type=Path)
    parser.add_argument("maps", nargs="*", default=list("jklmno"))
    args = parser.parse_args()
    targets = read(args.sight)["targets"]
    out = {}
    for m in args.maps:
        ground = Ground(args.work / m / "contact.res.samples")
        sites = sorted({(r["first"]["foot"][0], r["first"]["foot"][2]) for r in targets if r["map"] == m})
        both = []
        for root in (args.before, args.after):
            trees, young, herbs = table(root, m)
            scales = sorted(r[3] for r in trees)
            both.append(dict(adults=len(trees), young=len(young), herbs=len(herbs), kinds=kinds(trees), low=kinds(herbs),
                             least=round(scales[0], 3), under=sum(s < .7995 for s in scales), middle=round(median(scales), 3),
                             sites=look(ground, sites, trees, herbs)))
        out[m] = dict(before=both[0], after=both[1], at=sites)
        a, b = both
        print(f"{m}  성목 {a['adults']} -> {b['adults']}  young {a['young']} -> {b['young']}  보충 포기 {a['herbs']} -> {b['herbs']}"
              f"  최소 배율 {a['least']} -> {b['least']}  .80 미만 {a['under']} -> {b['under']}")
        for name in ("near", "adults30", "mid", "far", "blank"):
            old, new = ([r[name] for r in s["sites"]] for s in both)
            print(f"   {name:9} 중앙값 {median(old):g} -> {median(new):g}   0인 좌표 {old.count(0)} -> {new.count(0)}   {old} -> {new}")
    if args.json:
        args.json.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
