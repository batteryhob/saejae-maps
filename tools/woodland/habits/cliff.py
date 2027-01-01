"""벼랑에 뿌리를 기존 수형보다 길게 드러낸 3번과 4번 나무를 찾는다. 있으면 적고 1로 끝난다.

godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/small_trees.gd -- abcdefghijklmno /tmp/forest
python3 -B tools/woodland/habits/cliff.py /tmp/forest [맵들]

같은 자리에 같은 수종의 수형을 차례로 세워 견준다. 재는 것은 45도보다 가파른 땅이나 제 굵기보다 15 cm 넘게 뜬 데에서 겉으로 1 cm 넘게
이어져 나온 뿌리의 길이다. 줄기 속에 든 데는 뺀다. 0~2 가운데 가장 긴 것보다 10 cm 넘게 길면 적고, 그보다 짧은 수형을 함께 적는다.
KEEP에 적힌 나무는 적기만 하고 세지 않는다.
밑동이 한 몸인 지금의 그물에는 따로 꽂은 뿌리가 없다. 잴 것이 없으므로 2로 멈춘다.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from tools.woodland.audit import small_trees as audit  # noqa: E402

MORE, STEPS = .10, 8  # 더 드러나도 되는 길이(m)와 고리 사이를 나누는 수
# 0~2로 바꾸면 뿌리가 땅에 들었다가 3 cm 넘게 다시 솟는 자리. 벼랑에 조금 더 걸려도 그대로 둔다
KEEP = {("d", 6.502, -100.894), ("d", 99.481, 253.814), ("f", -260.567, -198.114)}


def tubes(verts, sides):
    """(줄기의 고리들, 뿌리마다의 고리들). 줄기는 첫 점이 든 조각이다."""
    roots = audit.roots(verts, sides)
    if not len(roots):
        print("줄기에서 떨어진 뿌리가 없다. 밑동이 한 몸인 그물은 접지 전수 검사(audit/small_trees.md)로 본다", file=sys.stderr)
        sys.exit(2)
    part = connected_components(coo_matrix((np.ones(len(sides)), sides.T), (len(verts),) * 2), directed=False)[1]
    ids = np.flatnonzero(part == part[0])
    wide = np.flatnonzero(np.abs(verts[ids] - verts[ids[0]]).max(1) < 1e-4)[1] + 1
    stem = ids[:len(ids) // wide * wide].reshape(-1, wide)
    return stem[verts[stem][:, :, 1].min(1) < 1.9][:, :-1], [ring[:, :-1] for ring in roots]


def lengths(land, stem, roots):
    """나무마다 벼랑에 이어 드러난 가장 긴 길이(m). stem과 roots는 나무 × 고리 × 둘레 × 3이다."""
    core = stem.mean(2)
    girth = np.linalg.norm(stem - core[:, :, None], axis=-1).mean(2)
    a, way, r = core[:, None, :-1], np.diff(core, axis=1)[:, None], girth[:, None]
    u = ((np.arange(STEPS) + .5) / STEPS)[:, None, None]
    best = np.zeros(len(stem))
    for ring in roots:
        line = (ring[:, :-1, None] + u * np.diff(ring, axis=1)[:, :, None]).reshape(len(ring), -1, *ring.shape[2:])
        mid = line.mean(2)
        step = np.repeat(np.linalg.norm(np.diff(ring.mean(2), axis=1), axis=-1) / STEPS, STEPS, axis=1)
        gap = line[..., 1] - land.soil(line[..., [0, 2]])[0]
        top = np.take_along_axis(line, gap.argmax(2)[:, :, None, None], 2)[:, :, 0]
        t = (((top[:, :, None] - a) * way).sum(-1) / np.maximum((way * way).sum(-1), 1e-9)).clip(0, 1)
        out = (np.linalg.norm(top[:, :, None] - a - t[..., None] * way, axis=-1) - r[..., :-1] - t * np.diff(r)).min(2) > 0
        ground, slope = land.soil(mid[..., [0, 2]])
        high = mid[..., 1] - ground > np.linalg.norm(line - mid[:, :, None], axis=-1).mean(2) + .15
        bare = (gap.max(2) > .01) & out & ((np.linalg.norm(slope, axis=-1) > 1) | high)
        run = np.zeros(len(ring))
        for k in range(step.shape[1]):
            run = np.where(bare[:, k], run + step[:, k], 0)
            best = np.maximum(best, run)
    return best


def study(folder, m):
    page, raw = json.loads((folder / f"{m}.json").read_text()), (folder / f"{m}.bin").read_bytes()
    land = audit.Terrain(page["height"], raw)
    rows = [r for r in page["rows"] if int(r[0][-1]) > 2]
    seen = [{} for _ in rows]
    for model in page["woods"]:
        kind, form = model.split("_0_")
        who = [i for i, r in enumerate(rows) if r[0].startswith(kind + "_")]
        for at in range(0, len(who), 64):
            some = who[at:at + 64]
            trial = [[model, *rows[i][1:]] for i in some]
            for _, lod, _, verts, sides, place in audit.stands(raw, trial, {model: page["woods"][model][:1]}, land):
                stem, roots = tubes(verts, sides)
                sizes = np.cumsum([stem.size] + [r.size for r in roots])
                spots = place(np.concatenate([stem.ravel()] + [r.ravel() for r in roots]))[:, 0]
                spots = [s.reshape(len(some), *shape, 3) for s, shape in zip(np.split(spots, sizes[:-1], 1), [stem.shape] + [r.shape for r in roots])]
                for i, v in zip(some, lengths(land, spots[0], spots[1:])):
                    seen[i][int(form)] = float(v)
    return rows, seen


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("folder", type=Path)
    p.add_argument("maps", nargs="?", default=audit.MAPS)
    args = p.parse_args()
    found = total = 0
    for m in args.maps:
        rows, seen = study(args.folder, m)
        total += len(rows)
        for r, v in zip(rows, seen):
            form, old = int(r[0][-1]), max((v[g] for g in v if g < 3), default=None)
            if old is not None and v[form] > old + MORE:
                kept = (m, round(r[10], 3), round(r[11], 3)) in KEEP
                found += not kept
                others = "그대로 둔다" if kept else "나은 수형 " + " ".join(str(g) for g in sorted(v) if v[g] <= old + MORE)
                print(f"{m.upper()} [{r[10]:.3f}, {r[11]:.3f}] {r[0].replace('_0_', '_')} {100 * v[form]:.0f} cm, 0~2는 {100 * old:.0f} cm까지. {others}")
    print(f"수형 3·4 {total}그루 가운데 {found}그루")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
