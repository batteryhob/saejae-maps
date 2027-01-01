#!/usr/bin/env python3
"""census.py가 '표에만 있음'으로 적은 포기의 까닭을 게임에 물어, 의도한 제외와 결함을 가른다.

python3 -B tools/woodland/audit/omit.py --census <census 결과 폴더> --out <프로젝트 밖 폴더>
  --game <폴더>      census가 센 판. 빼면 이 프로젝트다. 지문이 다르면 재지 않는다
  --maps ckl         고른 맵만 본다. D는 심는 길이 달라 보지 않는다

프로젝트와 census 결과는 읽기만 한다. godot 4.7.2, numpy, scipy가 있어야 하고 렌더러는 필요 없다.
끝나는 값: 0 모두 까닭이 있음, 1 결함이 있음, 2 재지 못함. 뜻과 한계는 docs/nature/omit.md에 있다.
"""
import argparse
import csv
import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

sys.dont_write_bytecode = True  # 저장소에 __pycache__를 남기지 않는다
import census

SCORCH = 0.24  # burn.gd의 graze()가 솎기 시작하는 탄 정도. 이보다 덜 탄 땅에서 빠졌으면 결함이다
SAME = 0.01  # 화면의 버퍼와 게임의 표를 같은 포기로 보는 거리(m)
FATES = ["섬", "비켜 섬", "탄 자리", "장부가 뺌", "부르지 않는 칸", "지물 바닥"]
HEAD = ["맵", "행", "종", "x", "y", "z", "판정", "까닭", "탄 정도", "선 x", "선 y", "선 z", "census가 적었나"]


def judge(fate, burnt, agreed, there, seen):
    """행 하나의 [까닭, 결함인가]. there는 게임이 말한 자리에 화면의 포기가 있는가, seen은 census가 그 칸을 셌는가."""
    if not agreed:
        return "행 하나의 판정과 칸을 통째로 심은 표가 다르다", True
    if fate in FATES[:2]:
        if there or not seen:
            return (fate if there else FATES[4]), False
        return "게임의 표에는 있는데 화면에 없다", True
    if there:
        return f"{fate}인데 화면에 서 있다", True
    if fate == "탄 자리" and burnt <= SCORCH:
        return "타지 않은 땅에서 빠졌다", True
    # 한 칸이 통째로 솎이면 화면에서 칸 자체를 찾을 수 없다. 게임이 확인한 사유를 우선한다.
    return fate, False


def compare(m, herbs, rows, plants, gaps):
    """맵 하나. omit.csv의 줄, 까닭마다의 수, 결함의 목록을 준다."""
    kind = np.array([herbs[r[0]][0].split("_")[0] for r in rows])
    goal = np.array([r[2:5] for r in rows], float)
    there = np.zeros(len(rows), bool)
    for name in np.unique(kind):
        mine = plants["at"][plants["name"] == name]
        if len(mine):
            there[kind == name] = cKDTree(mine).query(goal[kind == name])[0] < SAME
    streamed = plants["at"][np.isin(plants["where"], ["타일", "바깥 고리"])]
    tiles = set(map(tuple, np.floor(streamed[:, [0, 2]] / census.TILE).astype(int).tolist()))
    told = Counter((g["땅"], g["x"], g["y"], g["z"]) for g in gaps if g["맵"] == m and g["무엇"] == "표에만 있음")
    lines, count, bad = [], Counter(), Counter()
    for name, stands, (n, fate, *to, burnt, near, far) in zip(kind, there, rows):
        key, *at = herbs[n][:4]
        target = to if fate == "비켜 섬" else at
        mark = (str(name), *(str(round(v, 1)) for v in target))
        listed = told[mark] > 0 and not (fate == FATES[0] and stands)
        told[mark] -= listed
        count["적음"] += listed
        # census가 세었다고 적은 행은 같은 칸의 포기가 한 포기도 없더라도 비교한다.
        seen = listed or (at[0] // census.TILE, at[2] // census.TILE) in tiles
        why, broken = judge(fate, burnt, near and far, stands, seen)
        count["결함" if broken else why] += 1
        bad[why] += broken
        if not broken and why in (FATES[0], FATES[4]):
            continue
        lines.append([m, n, key, *(round(v, 3) for v in at), "결함" if broken else "의도", why, round(burnt, 2), *(round(v, 3) for v in to), "예" if listed else "아니오"])
    bad["census가 적었지만 까닭을 찾지 못했다"] += sum((+told).values())
    return lines, count, +bad


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--census", type=Path, required=True)
    ask.add_argument("--out", type=Path, required=True)
    ask.add_argument("--game", type=Path, default=census.HERE.parents[2])
    ask.add_argument("--maps", default="ckl")
    args = ask.parse_args()
    game, out = args.game.resolve(), args.out.resolve()
    if out == game or game in out.parents:
        ask.error("--out은 프로젝트 밖이어야 한다")
    if not args.maps or set(args.maps) - set(census.MAPS) or "d" in args.maps:
        ask.error("--maps는 d를 뺀 a부터 o까지의 글자다")
    before = json.loads((args.census / "census.json").read_text())
    with (args.census / "gaps.csv").open() as stream:
        gaps = list(csv.DictReader(stream))

    changed, source = census.refresh(game, out / "game")
    if before["source"] != source:
        raise RuntimeError(f"census는 {before['source']}을 셌는데 이 판은 {source}이다")
    if changed:
        census.godot(out, out / "log/import.log", "godot", "--headless", "--path", out / "game", "--import")

    table, listing, doubts = [], [], []
    for m in dict.fromkeys(args.maps):
        census.godot(out, out / "log" / f"{m}.log", "godot", "--headless", "--path", out / "game", "--audio-driver", "Dummy",
                     "--fixed-fps", "60", "--script", census.HERE / "omit.gd", "--", m, out / f"{m}.json")
        trace = json.loads((out / f"{m}.json").read_text())
        herbs = json.loads((out / "game/art/shared/edge" / f"{m}.json").read_text())["herbs"]
        lines, count, bad = compare(m, herbs, trace["rows"], np.load(args.census / "plants" / f"{m}.npz"), gaps)
        if len(trace["rows"]) != len(herbs):
            bad["배치표의 행을 다 보지 못했다"] = len(herbs) - len(trace["rows"])
        if trace["miscounted"]:
            bad["게임이 스스로 센 수와 심은 표가 다른 칸"] = len(trace["miscounted"])
        listing += lines
        doubts += [f"{m} {why} {n}" for why, n in bad.items()]
        table.append([m.upper(), len(herbs), *(count[fate] for fate in FATES), count["결함"], before["maps"][m]["rows"]["gone"], count["적음"]])

    with (out / "omit.csv").open("w", newline="") as stream:
        csv.writer(stream).writerows([HEAD, *listing])
    text = "\n".join([f"판 {source}", "", *census.sheet(["맵", "배치표의 행", *FATES, "결함", "census가 적은 것", "그 가운데 까닭을 찾은 것"], table),
                      "볼 것", "", *([f"- {row}" for row in doubts] or ["- 없음"])]) + "\n"
    (out / "omit.txt").write_text(text)
    print(text, end="")
    sys.exit(int(bool(doubts)))


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, KeyError) as err:
        print(f"재지 못했다: {err}", file=sys.stderr)
        sys.exit(2)
