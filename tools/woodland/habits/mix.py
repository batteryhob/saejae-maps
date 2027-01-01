"""배치표의 나무 가운데 수형 3번과 4번으로 선 그루를 관리한다. 표는 mix.json이고 [x, z]는 배치표의 자리(mm까지)다.

python3 -B tools/woodland/habits/mix.py            배치표가 mix.json과 같은지 본다. 다르면 적고 1로 끝난다
python3 -B tools/woodland/habits/mix.py --apply    mix.json대로 수형 번호만 고쳐 쓴다. 숲을 다시 만든 뒤에 돌린다
--project로 다른 사본을, 뒤에 맵 글자를 적어 일부 맵만 고른다.

바꾸는 것은 art/<맵>/siting.json과 D의 site/ledger.json, site/silhouettes.json에 적힌 수형 번호 하나뿐이다. 나머지 글자는 그대로 둔다.
고른 맵을 모두 살핀 뒤에 쓴다. 두 번 적힌 자리나 어긋난 줄이 하나라도 있으면 아무것도 쓰지 않고 1로 끝난다.
"""
import argparse
import collections
import json
import math
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MAPS = "abcdefghijklmno"
KINDS = ("pine", "oak", "cherry", "maple", "gold", "zelkova", "willow", "hornbeam", "birch")
NUMBER = r"-?\d+(?:\.\d+)?(?:e-?\d+)?"
ROW = re.compile(r'\["(%s)_\d_(\d)",(%s),(%s),' % ("|".join(KINDS), NUMBER, NUMBER))
LEDGER = re.compile(r'\["(pine|oak|deciduous|birch|zelkova|willow|hornbeam)",(%s),(%s),%s,%s,(\d)(?:\.0)?\]' % ((NUMBER,) * 4))
SHAPE = re.compile(r"\[(%s),(%s),(\d)(?:\.0)?," % (NUMBER, NUMBER))


def spot(x, z):
    return round(float(x), 3) + 0.0, round(float(z), 3) + 0.0


def stand(kind, x, z):
    """D의 배치표는 수종을 크게만 적는다. art/d/field.gd의 stand()와 같은 식으로 벚나무를 가린다."""
    patch = math.sin(.127 * x + .067 * z) + math.cos(.083 * z - .038 * x)
    return "cherry" if kind == "deciduous" or kind == "oak" and patch > .78 else kind


def once(where, pairs):
    """이름이나 자리마다 하나씩 담는다. 두 번 적힌 것은 뒤엣것이 앞엣것을 말없이 덮으므로 멈춘다."""
    pairs = list(pairs)
    twice = [key for key, n in collections.Counter(key for key, _ in pairs).items() if n > 1]
    if twice:
        raise ValueError("%s에 두 번 적힌 것 %d: %s" % (where, len(twice), twice[:12]))
    return dict(pairs)


class Plan:
    """맵 하나의 배치표. rows는 자리 → [수종, 수형, 글의 번호, 글에서 수형이 적힌 자리]다."""

    def __init__(self, project, m):
        home = Path(project) / "art" / m
        self.paths = [home / "site/ledger.json", home / "site/silhouettes.json"] if m == "d" else [home / "siting.json"]
        self.text = [p.read_text(encoding="utf-8") for p in self.paths]
        if m != "d":
            self.rows = once(self.paths[0], ((spot(hit[3], hit[4]), [hit[1], int(hit[2]), 0, hit.start(2)]) for hit in ROW.finditer(self.text[0])))
            return
        # D에서 silhouettes.json에 적힌 나무는 거기 적힌 수형으로 선다
        shape = once(self.paths[1], ((spot(hit[1], hit[2]), hit) for hit in SHAPE.finditer(self.text[1])))
        rows = []
        for hit in LEDGER.finditer(self.text[0]):
            key = spot(hit[2], hit[3])
            at = [1, shape[key].start(3)] if key in shape else [0, hit.start(4)]
            rows.append((key, [stand(hit[1], float(hit[2]), float(hit[3])), int(self.text[at[0]][at[1]]), *at]))
        self.rows = once(self.paths[0], rows)

    def set(self, key, form):
        row = self.rows[key]
        text = self.text[row[2]]
        self.text[row[2]] = text[:row[3]] + str(form) + text[row[3] + 1:]
        row[1] = form


def save(plans):
    """바뀐 파일만 쓴다. 새 글을 모두 곁에 적은 다음에 갈아 끼우므로 적다가 멎으면 배치표는 그대로다."""
    done = {p: t for plan in plans for p, t in zip(plan.paths, plan.text) if p.read_text(encoding="utf-8") != t}
    fresh = {p: p.with_name(p.name + ".new") for p in done}
    try:
        for p, new in fresh.items():
            new.write_text(done[p], encoding="utf-8")
        for p, new in fresh.items():
            new.replace(p)
    finally:
        for new in fresh.values():
            new.unlink(missing_ok=True)
    return list(done)


def wanted(table, m):
    rows = [(spot(x, z), (model.split("_")[0], int(model[-1]))) for model, spots in table.get(m, {}).items() for x, z in spots]
    return once("mix.json의 " + m, rows)


def tally(count):
    """수종마다 수형 0번부터의 그루 수."""
    forms = range(1 + max(form for _, form in count))
    return " ".join("%s %s" % (k, "/".join(str(count[k, g]) for g in forms)) for k in KINDS if any(count[k, g] for g in forms))


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("maps", nargs="?", default=MAPS)
    p.add_argument("--apply", action="store_true")
    p.add_argument("--project", type=Path, default=HERE.parents[2])
    args = p.parse_args()
    table = json.loads((HERE / "mix.json").read_text(), object_pairs_hook=lambda pairs: once("mix.json", pairs))
    plans, wrong, total = [], 0, collections.Counter()
    for m in args.maps:
        plan, want, notes = Plan(args.project, m), wanted(table, m), []
        plans.append(plan)
        for key, (kind, form) in want.items():
            row = plan.rows.get(key)
            if not row or row[0] != kind:
                notes.append("%s %s_%d 자리에 %s" % (key, kind, form, row[0] if row else "나무가 없다"))
            elif row[1] != form:
                if args.apply:
                    plan.set(key, form)
                else:
                    notes.append("%s %s_%d 자리에 %s_%d" % (key, kind, form, kind, row[1]))
        notes += ["%s %s_%d는 표에 없다" % (key, row[0], row[1]) for key, row in plan.rows.items() if row[1] > 2 and key not in want]
        count = collections.Counter((row[0], row[1]) for row in plan.rows.values())
        total += count
        print(m.upper(), tally(count))
        for note in notes[:12] + (["… %d줄 더" % (len(notes) - 12)] if len(notes) > 12 else []):
            print("  ", note)
        wrong += len(notes)
    print("전체", tally(total))
    print("어긋난 줄 %d%s" % (wrong, ". 아무것도 쓰지 않았다" if args.apply and wrong else ""))
    for path in save(plans) if args.apply and not wrong else []:
        print("고침", path)
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
