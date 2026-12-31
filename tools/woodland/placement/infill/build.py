#!/usr/bin/env python3
"""A–I의 축소 성목을 온전한 크기로 되돌리고, 보이는 빈 사면·물가·벽 발치를 성목과 낮은 식생으로 채운다.

  python3 tools/woodland/placement/infill/build.py --before <채우기 전 프로젝트> --out <새 폴더> [맵...]

장부는 늘 --before에서 시작하고 작업은 <out>/game 사본에서 한다. 같은 폴더로 다시 돌리면 지형과 채우기 전 표본은 다시 재지 않는다.
화면에서 걸린 나무는 trim.json에 자리를 적고 --trim을 준다. 다시 고르지 않고 <out>/game의 결과에서 그 그루만 뺀다.
판단과 수량은 <out>/<맵>/report.json에 남는다. 필요한 것은 ../README.md의 전체 생성과 같다.
"""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
PLACEMENT = HERE.parent
sys.path[:0] = [str(HERE), str(PLACEMENT), str(PLACEMENT / "runtime")]
import stands  # noqa: E402
import sward  # noqa: E402
from ledger import Ledger, f32  # noqa: E402
from terrain import Land, Spots, Survey, families, poses  # noqa: E402
from wash import _water, raster  # noqa: E402
sys.path.insert(0, str(PLACEMENT.parents[2] / ".agents/skills/saejae-level-review/scripts"))
from runtime_files import copy_game  # noqa: E402

SEED = 91531
FILES = ("clearance.json", "contact.res", "wash.res", "siting.json")
WIDE, TILT = .88, .24  # 새로 세운 나무가 지형에 맞추며 좁아지거나 기울어도 되는 만큼
CHIP = .62  # 나무에 자리를 내주고 치워도 되는 잔돌의 반지름
BRUSH = 2.6  # 옛 어린 나무 자리의 둘레. 관목(art/shared/shrubs)이 들어설 곳이라 새 성목이 비켜 선다


class Work:
    def __init__(self, before, out):
        self.before, self.out, self.game = before, out, out / "game"
        self.env = dict(os.environ, HOME=str(out / "home"), GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME"):
            self.env.pop(key, None)
        if not self.game.exists():
            copy_game(before, self.game)
            # space.gd와 tiles.gd가 res:// 아래에서 상속하는 두 스크립트만 검사 사본에 둔다.
            for name in ("j_o/sight.gd", "placement/runtime/meadow.gd"):
                target = self.game / "tools/woodland" / name
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(PLACEMENT.parent / name, target)
            self.godot(None)
        (out / "bin").mkdir(exist_ok=True)
        for name, source in (("solve", PLACEMENT / "solver/solve.cpp"), ("sight", PLACEMENT.parent / "j_o/sight.cpp")):
            if not (out / "bin" / name).exists():
                subprocess.run([os.environ.get("CXX", "g++"), "-std=c++17", "-O3", "-ffp-contract=off", str(source), "-o", str(out / "bin" / name)], check=True)

    def godot(self, script, *args):
        cmd = ["godot", "--headless", "--path", str(self.game)]
        cmd += ["--fixed-fps", "60", "--script", str(script), "--", *map(str, args)] if script else ["--import"]
        # 한 폴더에서는 엔진을 한 번에 하나만 띄운다.
        done = subprocess.run(["flock", str(self.out / "godot.lock"), *cmd], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=5400)
        if done.returncode or "ERROR:" in done.stdout or "SCRIPT ERROR" in done.stdout:
            raise RuntimeError(f"{script or 'import'} {args}\n{done.stdout[-3000:]}")
        return done.stdout

    def tool(self, name, *args):
        return subprocess.run([str(self.out / "bin" / name), *map(str, args)], stdout=subprocess.PIPE, text=True, timeout=3600).stdout.splitlines()


class Map:
    def __init__(self, work, m, fresh=True):
        self.work, self.m = work, m
        self.at = work.out / m
        self.at.mkdir(exist_ok=True)
        art = work.game / "art"
        for path in [] if not fresh else [f"{m}/{n}" for n in FILES] + [f"shared/edge/{m}.json", f"shared/groves/{m}.json"] + (["d/site/ledger.json", "d/site/wash.res"] if m == "d" else []):
            if (work.before / "art" / path).exists():
                shutil.copyfile(work.before / "art" / path, art / path)
        self.book = Ledger(art, m)
        self.rng = np.random.default_rng(SEED + ord(m))
        self.report = {"map": m}

    # 측정 ------------------------------------------------------------------

    def once(self, name, make):
        if not (self.at / name).exists():
            make()
        return self.at / name

    def measure(self):
        w, m, at = self.work, self.m, self.at
        self.once("land.f32", lambda: w.godot(HERE / "land.gd", m, at / "land"))
        self.once("space.rays", lambda: w.godot(HERE / "space.gd", m, at / "space.rays"))
        self.once("before.bin", lambda: self.survey("before"))
        self.land = Land(at / "land", w.game / "art/shared/hanji.png")
        self.start = Survey(at / "before.bin")
        self.dims = families(self.start)
        trees, stones = poses(self.start)
        self.stones = Spots(stones)
        pinned = [(p[0], p[2]) for s in self.land.info["solids"] if s["kind"] == "pine" for p in s["at"]]
        young = {(f32(r[1]), f32(r[2])) for r in self.book.data["edge"]["young"]}
        moved = {(f32(r[0]), f32(r[1])): (f32(r[2]), f32(r[4])) for r in self.book.data["groves"]}
        young = {moved.get(p, p) for p in young}
        self.land.brush = stands.spared(m, self.land)
        for x, z in young:
            self.land.brush |= np.hypot(self.land.X - x, self.land.Z - z) < BRUSH
        self.adults = self.book.match([t for t in trees if (f32(t[2]), f32(t[3])) not in young], pinned)
        self.report["before"] = dict(adults=len(self.adults), young=len(young), herbs=len(self.book.data["edge"]["herbs"]))

    def survey(self, label):
        path = self.at / f"{label}.bin"
        log = self.work.godot(PLACEMENT / "runtime/survey.gd", self.m, path, self.at / "contact.res")
        if f"CLEARANCE {self.m} " not in log:
            raise RuntimeError(f"{self.m}: incomplete survey")
        return path

    def bars(self, jobs):
        (self.at / "jobs.json").write_text(json.dumps(jobs))
        self.work.godot(HERE / "bars.gd", self.m, self.at / "jobs.json", self.at / "bars.json")
        return json.loads((self.at / "bars.json").read_text())

    # 성목 ------------------------------------------------------------------

    def trees(self):
        m, book, rng = self.m, self.book, self.rng
        lost = len(book.data["edge"]["young"])
        keys = {(f32(r[1]), f32(r[2])) for r in book.data["edge"]["young"]}
        book.data["edge"]["young"] = []
        for name in ("groves",):
            book.data[name] = [r for r in book.data[name] if (f32(r[0]), f32(r[1])) not in keys]
        book.data["clearance"]["trees"] = [r for r in book.data["clearance"]["trees"] if (f32(r[0]), f32(r[1])) not in keys]
        small = [t for t in self.adults if stands.shrunken(t, self.dims)]
        tight = [t for t in small if t["fixed"]]
        repair = stands.repair_jobs(m, self.land, self.adults, self.dims, rng)
        gone = {id(t): n for n, t in enumerate(small) if not t["fixed"]}
        for t in small:
            if not t["fixed"]:
                book.remove(t)
        keep = [t for t in self.adults if id(t) not in gone]
        # 한 그루의 여러 자리는 같은 번호(one)를 나눠 갖는다. 한 자리에 서면 나머지는 버린다.
        rows = [(x, z, 0., shapes, {"why": "repair", "one": gone[id(t)], "was": [t["kind"], t["variant"], round(t["x"], 2), round(t["z"], 2), round(t["tall"], 3)]})
                for t, x, z, shapes in repair]
        falls = stands.Falls(self.land, keep, self.dims)
        fresh = stands.candidates(m, self.land, keep, self.stones, self.dims, falls, rng)
        rows += [(x, z, want, shapes, {"why": "new", "rank": round(rank, 2)}) for rank, x, z, want, shapes in fresh]
        jobs = [[round(x, 3), round(z, 3), round(s[4], 3), round(s[5], 3)] for x, z, _, shapes, _ in rows for s in shapes]
        answers = iter(self.bars({"tree": jobs})["tree"])
        passed = [[next(answers) == "" for _ in shapes] for _, _, _, shapes, _ in rows]
        print(m, "shrunken", len(small), "fixed", len(tight), "candidates", len(fresh), "pass", sum(map(any, passed)), flush=True)
        stems = Spots((t["x"], t["z"], 0., (t["kind"], t["variant"])) for t in keep)
        picked, done, stood = [], set(), set()
        for turn in range(3):
            todo = [n for n in range(len(rows)) if n not in done and any(passed[n])]
            made = stands.settle(m, [(*rows[n][:4], {**rows[n][4], "n": n}) for n in todo], stems, self.stones, [passed[n] for n in todo], stood, falls)
            if not made:
                break
            for t in made:
                done.add(t["n"])
                book.add(t)
            picked += made
            bad = self.sift(picked)
            for t in bad:
                n = t["n"]
                done.discard(n)
                stood.discard(t.get("one"))
                for k, s in enumerate(rows[n][3]):
                    if (s[0], s[1], s[2]) == (t["kind"], t["variant"], t["scale"]):
                        passed[n][k] = False
                picked.remove(t)
                book.remove(t)
                falls.stand(t["x"], t["z"], t["r"], t["h"], -1)
                cell = stems.bins[math.floor(t["x"] / 6), math.floor(t["z"] / 6)]
                cell[:] = [r for r in cell if (r[0], r[1]) != (t["x"], t["z"])]
            print(m, "turn", turn, "made", len(made), "bad", len(bad), "standing", len(picked), flush=True)
        self.new, self.stems = picked, stems
        self.report["falls"] = falls.lost()
        back = [t for t in picked if t["why"] == "repair"]
        shift = [math.dist((t["x"], t["z"]), t["was"][2:4]) for t in back]
        self.report["trees"] = dict(young_removed=lost, shrunken=len(small), shrunken_fixed_by_map=len(tight), restored=len(back), in_place=sum(d < .1 for d in shift),
                                    taken_out=len(gone) - len(back), planted=len(picked) - len(back), scale=[min(t["scale"] for t in picked), max(t["scale"] for t in picked)],
                                    height=[round(min(t["h"] for t in picked), 2), round(max(t["h"] for t in picked), 2)])

    def sift(self, picked):
        """실제 세 거리 모델을 지면·바위·비워 둘 공간에 대 본다. 맞출 수 있는 것은 기울이고, 못 서는 나무를 돌려준다."""
        book = self.book
        mine = {(f32(t["x"]), f32(t["z"])): t for t in picked}
        for t in picked:
            t.pop("turn", None)
        book.data["clearance"]["trees"] = [r for r in book.data["clearance"]["trees"] if (f32(r[0]), f32(r[1])) not in mine]
        book.save()
        path = self.survey("now")
        lines = self.work.tool("solve", path)
        if not lines or not lines[0].startswith("COUNT "):
            raise RuntimeError(f"{self.m}: the solver did not finish")
        bad, tree, chips = {}, None, []
        for r in map(str.split, lines[1:]):
            at = f32(r[1]), f32(r[2])
            if r[0] == "TREE":
                tree = mine.get(at)
                if tree is None:
                    continue
                turn = list(map(float, r[6:10]))
                if r[5] != "1" or math.hypot(*turn[:2]) < WIDE or math.hypot(*turn[2:]) > TILT or tree["scale"] * math.hypot(*turn[:2]) < .75:
                    bad[at] = tree
                else:
                    tree["turn"] = turn
            elif tree is not None:
                if min(((d, row[2]) for d, row in self.stones.near(*at, .05)), default=(0., 9.))[1] > CHIP:
                    bad[f32(tree["x"]), f32(tree["z"])] = tree
                else:
                    chips.append((tree, at))
        for line in self.work.tool("sight", path, self.at / "space.rays"):
            r = line.split()
            if r[0] == "CROSS" and r[1] == "TREE" and (f32(r[2]), f32(r[3])) in mine:
                bad[f32(r[2]), f32(r[3])] = mine[f32(r[2]), f32(r[3])]
        for at, t in mine.items():
            if at not in bad and "turn" in t:
                book.lean(t, t["turn"])
        for t, at in chips:
            if (f32(t["x"]), f32(t["z"])) not in bad:
                book.clear_stone(*at)
        path.unlink()
        return list(bad.values())

    # 낮은 식생 -------------------------------------------------------------

    def herbs(self):
        land, book = self.land, self.book
        near = Spots((t["x"], t["z"], 0., None) for t in self.new)
        old = book.data["edge"]["herbs"]
        kept = [r for r in old if not any(True for _ in near.near(r[1], r[3], .5))]
        rows, count = sward.plan(self.m, land, self.stones, self.stems, self.new, self.rng)
        jobs = [[x, z, round(sward.SIZE[k.split("_")[0]][0] * s, 3), round(sward.SIZE[k.split("_")[0]][1] * s, 3)] for k, x, z, s, _, _ in rows]
        passed = self.bars({"low": jobs})["low"]
        why = {}
        added = []
        for row, bar in zip(rows, passed):
            if bar:
                for name in bar.split(","):
                    why[name] = why.get(name, 0) + 1
                continue
            added.append(row)
        self.added = added
        book.data["edge"]["herbs"] = kept + [self.herb(r) for r in added]
        kinds = {}
        for r in added:
            kinds[r[0].split("_")[0]] = kinds.get(r[0].split("_")[0], 0) + 1
        self.report["herbs"] = dict(planned=count, added=len(added), kinds=kinds, refused=why, under_new_trunks=len(old) - len(kept))
        print(self.m, "herbs", self.report["herbs"], flush=True)

    def herb(self, row):
        key, x, z, scale, angle, _ = row
        h = self.start.height
        rise = math.hypot(h(x + .5, z) - h(x - .5, z), h(x, z + .5) - h(x, z - .5))
        return [key, x, round(h(x, z) - .035 - .06 * rise, 4), z, scale, angle]

    def grass(self, trees, cells):
        """고친 칸의 풀과 낮은 꽃을 펼쳐 지면, 바위, 뿌리와 대조한다. 뿌리 자리마다 검사기의 제안을 준다."""
        path = self.at / "after.meadow"
        (self.at / "tiles.json").write_text(json.dumps(sorted(cells)))
        self.work.godot(HERE / "tiles.gd", self.m, path, self.at / "tiles.json")
        out = {}
        for line in self.work.tool("solve", trees, path)[1:]:
            _, _, _, *v = line.split()
            out["meadow", *map(float, v[:3])] = list(map(float, v))
        for line in self.work.tool("solve", trees, "--flora", f"{path}.flora", self.m):
            if line.split()[0] not in ("COUNT", "GROUP"):
                _, kind, _, *v = line.split()
                out[kind, *map(float, v[:3])] = list(map(float, v))
        for name in (path, Path(f"{path}.flora")):
            name.unlink()
        return out

    def meadow(self, trees):
        """A–F. 새로 닿는 포기만 비킨다. 보탠 포기가 닿으면 그 행을 빼고, 새 밑동에 닿은 원래 풀은 장부에 비킬 자리를 적는다."""
        plan = self.book.data["clearance"]
        tables = {"meadow": plan["meadow"], **plan.setdefault("flora", {})}
        edits = dict(moved=0, removed=0, dropped=0, untouched=0)
        trunks = Spots((t["x"], t["z"], 0., None) for t in self.new)
        tile = lambda x, z: (math.floor(x / 10), math.floor(z / 10))
        cells = {tile(t["x"] + a, t["z"] + b) for t in self.new for a in (-2, 2) for b in (-2, 2)} | {tile(r[1], r[2]) for r in self.added}
        for turn in range(6):
            self.book.save()
            herbs = self.book.data["edge"]["herbs"]
            split = len(herbs) - len(self.added)
            mine = {(f32(r[1]), f32(r[3])) for r in herbs[split:]}
            drop, again, other = set(), set(), 0
            for (kind, *point), row in sorted(self.grass(trees, cells).items()):
                spot = tuple(map(f32, point))
                if (spot[0], spot[2]) in mine:
                    drop.add((spot[0], spot[2]))
                    continue
                if not any(True for _ in trunks.near(spot[0], spot[2], 2.6)):
                    other += 1  # 채우기 전부터 있던 접촉이다
                    continue
                rows = tables.setdefault(kind, [])
                prior = next((r for r in rows if len(r) > 3 and tuple(map(f32, r[3:6])) == spot), None)
                if prior:
                    prior[3:] = row[3:]
                else:
                    rows.append(row)
                    rows.sort()
                again.add(tile(spot[0], spot[2]))
                edits["moved" if len(row) > 3 else "removed"] += 1
            edits["dropped"] += len(drop)
            edits["untouched"] = max(edits["untouched"], other)
            self.added = [r for r, h in zip(self.added, herbs[split:]) if (f32(h[1]), f32(h[3])) not in drop]
            self.book.data["edge"]["herbs"] = herbs[:split] + [h for h in herbs[split:] if (f32(h[1]), f32(h[3])) not in drop]
            for kind, rows in tables.items():
                if kind != "meadow":
                    plan["flora"][kind] = rows
            print(self.m, "grass turn", turn, "tiles", len(cells), edits, flush=True)
            cells = again
            if not cells:
                self.book.save()
                break
        else:
            raise RuntimeError(f"{self.m}: grass contacts remain")
        self.report["grass"] = edits

    # 음영 ------------------------------------------------------------------

    def light(self):
        art = self.work.game / "art" / self.m
        if self.m == "d":
            done = subprocess.run([sys.executable, str(PLACEMENT / "runtime/bake.py"), "d", str(self.at)], stdout=subprocess.PIPE, text=True, check=True)
            w, h = done.stdout.split()
            pixels, goal = self.at / "pixels.rgba", art / "site/wash.res"
        else:
            samples = self.at / "contact.res.samples"
            out = raster(self.m, samples)
            banks = np.array(self.land.info.get("banks", []), np.float32)
            if len(banks):
                out[:, :, 1] = _water(out.shape[:2], banks, np.fromfile(samples, "<f4", count=2)) * 255
            h, w, _ = out.shape
            pixels, goal = self.at / "wash.rgba", art / "wash.res"
            out.tofile(pixels)
        self.work.godot(PLACEMENT / "runtime/wash.gd", pixels, w, h, self.at / "wash.res", *(["no-mips"] if self.m == "d" else []))
        shutil.copyfile(self.at / "contact.res", art / "contact.res")
        shutil.copyfile(self.at / "wash.res", goal)
        for name in ("wash.rgba", "pixels.rgba", "contact.res.samples", "contact.res.flow", "contact.res.stamps", "contact.res.bounds"):
            (self.at / name).unlink(missing_ok=True)

    def trim(self):
        """trim.json에 적힌 새 성목을 뺀다. 고르기와 풀이 다 끝난 뒤라 다른 그루와 포기는 그대로다."""
        spots = json.loads((HERE / "trim.json").read_text()).get(self.m, [])
        gone = [r for r in self.book.rows() if any(math.dist(r[1:3], spot) < .1 for spot in spots)]
        for row in gone:
            self.book.remove({"row": row})
        self.book.save()
        return len(gone)

    def run(self):
        self.measure()
        self.trees()
        self.herbs()
        self.book.save()
        path = self.survey("after")
        if self.m <= "f":
            self.meadow(path)
        self.finish(path)

    def redo(self):
        """이미 만든 결과에서 trim.json의 나무만 뺀다."""
        self.land = Land(self.at / "land", self.work.game / "art/shared/hanji.png")
        self.report = json.loads((self.at / "report.json").read_text())
        self.finish(None)

    def finish(self, path):
        cut = self.trim()
        if cut:
            self.report["trees"]["trimmed"] = self.report["trees"].get("trimmed", 0) + cut
        if cut or path is None:
            path = self.survey("after")
        lines = self.work.tool("solve", path)
        if len(lines) != 1 or not lines[0].startswith("COUNT "):
            known = {tuple(l.split()[1:3]) for l in self.work.tool("solve", self.at / "before.bin")[1:]}
            left = [l for l in lines[1:] if tuple(l.split()[1:3]) not in known]
            if left:
                raise RuntimeError(f"{self.m}: contacts remain {left[:4]}")
        self.report["count"] = lines[0]
        self.light()
        (self.at / "report.json").write_text(json.dumps(self.report, ensure_ascii=False, indent=1) + "\n")
        print(self.m, "DONE", json.dumps(self.report, ensure_ascii=False), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--before", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--trim", action="store_true", help="다시 고르지 않고 trim.json의 나무만 뺀다")
    parser.add_argument("maps", nargs="*", metavar="맵", help="a부터 i까지. 적지 않으면 모두")
    args = parser.parse_args()
    maps = list(dict.fromkeys(args.maps)) or list("abcdefghi")
    before, out = args.before.resolve(strict=True), args.out.resolve()
    if not set(maps) <= set("abcdefghi") or out.is_relative_to(before):
        parser.error("Maps are a to i, and --out must be outside --before")
    out.mkdir(parents=True, exist_ok=True)
    work = Work(before, out)
    for m in maps:
        Map(work, m, False).redo() if args.trim else Map(work, m).run()


if __name__ == "__main__":
    main()
