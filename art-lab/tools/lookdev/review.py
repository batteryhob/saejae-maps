"""Build a standalone HTML comparison from compare_looks.py pair and sweep folders."""

import argparse
import base64
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess

HERE = Path(__file__).resolve().parent
MAPS = ["감돌벼루", "도래골", "송곳니재", "너럭여울", "겹굽이벼랑", "감투바위재"]
CAPTIONS = {
    "d-crest": "능선",
    "d-ford": "첫 여울",
    "d-falls": "폭포",
    "a-road209": "감돌벼루",
    "b-road209": "도래골",
    "c-road209": "송곳니재",
    "d-road209": "너럭여울",
    "e-road209": "겹굽이벼랑",
    "f-road209": "감투바위재",
}
TRIALS = [
    (
        "crown",
        "나뭇잎",
        "d-ford",
        "물가 버드나무 그늘과 늘어진 잎끝",
        [
            ("c1", "수관 명암", "잎 뭉치의 둥근 형태를 따라 밝은 면과 어두운 면을 나눴습니다."),
            ("c2", "청록과 연두", "잎 그늘부터 햇빛을 받은 면까지 색을 단계별로 나눴습니다."),
            ("c3", "가장자리 빛", "잎 가장자리와 빛이 비치는 잎에 밝은 색을 얹었습니다."),
        ],
    ),
    (
        "grass",
        "풀잎",
        "f-road209",
        "길 양옆의 풀밭",
        [
            ("g1", "군락별 색", "포기마다 흩어지던 색을 묶고 그늘진 풀밭에 비취색을 더했습니다."),
            (
                "g2",
                "잎끝의 붓결",
                "풀잎이 비틀리는 방향을 따라 한쪽이 먼저 끊기는 밝은 획을 넣었습니다.",
            ),
            (
                "g3",
                "바람과 잔결",
                "포기와 잎끝의 흔들림을 나누고 가느다란 잎의 명암 차를 줄였습니다. 정지 화면에서는 잎의 잔결을 비교해 보세요.",
            ),
            (
                "g4",
                "가는 잎의 명암",
                "몇 픽셀로 가늘어진 잎은 주변 포기의 중간색에 가깝게 칠하고, 넓은 잎 위에는 밝은 획을 남겼습니다.",
            ),
        ],
    ),
    (
        "stone",
        "바위",
        "f-road209",
        "왼쪽 비탈과 골짜기 뒤편의 절벽",
        [
            ("s1", "사선 붓결", "바위 표면에 길고 짧은 사선 획을 겹쳐 한국화의 준법을 표현했습니다."),
            (
                "s2",
                "면을 잇는 붓결",
                "바위의 윗면과 옆면에서 붓결이 이어지도록 세 방향의 무늬를 섞었습니다.",
            ),
            (
                "s3",
                "명암 세 단계",
                "짙은 쪽빛 그늘과 햇빛 받은 황토색 면 사이에 푸른 중간색을 넣었습니다.",
            ),
        ],
    ),
    (
        "air",
        "먼 산",
        "d-crest",
        "겹쳐 보이는 능선 사이의 경계",
        [
            ("a1", "푸른 원경", "먼 산으로 갈수록 수목과 암벽에 맑은 푸른색을 보탰습니다."),
            ("a2", "골안개", "먼 산허리에만 옅은 안개를 더해 능선 사이의 깊이를 표현했습니다."),
        ],
    ),
    (
        "edge",
        "잎의 윤곽",
        "d-ford",
        "왼쪽의 늘어진 버들잎과 맞은편 소나무",
        [
            (
                "e1",
                "멀리 보이는 잎",
                "화면에서 작아지는 잎 뭉치의 두께가 달라지는 정도를 보정했습니다.",
            ),
            (
                "e2",
                "버들잎 잔결",
                "작은 잎의 두께 보정은 낮추고, 멀리서 한 픽셀보다 작아지는 버들잎의 잔결을 묶었습니다.",
            ),
        ],
    ),
    (
        "bark",
        "나무껍질",
        "d-crest",
        "화면 양쪽 나무의 줄기와 가지",
        [
            ("b1", "먹선 한 겹", "줄기를 따라 가늘어지는 먹선과 밝은 결을 한 겹 넣었습니다."),
            ("b2", "먹선 두 겹", "서로 다른 굵기의 획을 겹쳐 빛을 받는 면과 갈라진 결을 드러냈습니다."),
        ],
    ),
]


def sig(path):
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a PNG: {path}")
    w, h = struct.unpack(">II", data[16:24])
    return hashlib.sha256(data).hexdigest(), w, h


def collect(pairs, sweep, notes):
    images = {}

    def photo(root, base, tag, expect):
        key = base[0]
        codes = dict(json.loads((root / (key + ".json")).read_text())["variants"])
        if codes.get(tag) != expect:
            raise ValueError(f"Unexpected code for {base} {tag}")
        image = root / f"{base}-{tag}.png"
        digest, w, h = sig(image)
        if digest not in images:
            images[digest] = (len(images), image, w, h)
        return images[digest][0]

    def source(root, base):
        i = "abcdef".index(base[0])
        ref = photo(root, base, "ref", "000000")
        if ref != photo(root, base, "same", "000000"):
            raise ValueError(f"The repeat control changed for {base}")
        return dict(
            map=f"{i + 1:02d}",
            scene=CAPTIONS[base],
            name=MAPS[i],
            season="늦겨울 · 초봄" if i < 3 else "봄",
            site=base,
            before=ref,
        )

    pick = None
    scenes = []
    for base in CAPTIONS:
        controls = dict(json.loads((pairs / (base[0] + ".json")).read_text())["variants"])
        selected = controls["pick"]
        if len(selected) != len(TRIALS) or any(
            level not in "0123456789" or int(level) > len(group[4])
            for level, group in zip(selected, TRIALS)
        ):
            raise ValueError(f"Unknown selected recipe {selected}")
        if pick is not None and selected != pick:
            raise ValueError("Mixed selected recipes")
        pick = selected
        scenes.append(
            dict(source(pairs, base), after=photo(pairs, base, "pick", pick), note=notes.get(base, ""))
        )
    groups = []
    for i, (tag, title, base, hint, choices) in enumerate(TRIALS):
        group = source(sweep, base)
        shots = []
        for j, (suffix, label, comment) in enumerate(choices, 1):
            code = "0" * i + str(j) + "0" * (len(TRIALS) - i - 1)
            image = photo(sweep, base, suffix, code)
            if image == group["before"]:
                raise ValueError(f"{suffix} did not affect {base}. Choose a representative site.")
            shots.append(dict(image=image, label=label, comment=comment, id=j))
        groups.append(
            dict(
                group,
                title=title,
                shots=shots,
                best=int(pick[i]),
                tag=tag,
                note=notes.get(tag, ""),
                hint=hint,
            )
        )
    photos = list(images.values())
    for item in scenes + groups:
        w, h = photos[item["before"]][2:]
        item.update(width=w, height=h)
        for shot in item.get("shots", [dict(image=item.get("after"))]):
            if photos[shot["image"]][2:] != (w, h):
                raise ValueError("Mixed capture sizes")
    return scenes, groups, photos


def evidence(pairs, sweep):
    """Use PNG bytes, before publication compression. Refuse mixed or stale trials."""
    scenes, groups, photos = collect(pairs, sweep, {})

    def digest(index):
        return sig(photos[index][1])[0]

    selection = "".join(str(group["best"]) for group in groups)
    trials = []
    for i, group in enumerate(groups):
        for shot in group["shots"]:
            code = "0" * i + str(shot["id"]) + "0" * (len(groups) - i - 1)
            trials.append(
                dict(
                    shot=group["site"],
                    code=code,
                    before=digest(group["before"]),
                    after=digest(shot["image"]),
                )
            )
    main = {}
    for scene in scenes:
        before = digest(scene["before"])
        after = digest(scene["after"])
        if before == after:
            raise ValueError(f"No change at {scene['site']}")
        main[scene["site"]] = dict(ref=before, pick=after, same=before)

    def size(rows):
        dims = {(row["width"], row["height"]) for row in rows}
        if len(dims) != 1:
            raise ValueError(f"Different sizes in one series: {dims}")
        return list(dims.pop())

    return dict(
        selection=selection, trialSize=size(groups), pairedSize=size(scenes), trials=trials, main=main
    )


def movement_stats(wind, pan):
    rows = []
    for report, count, method in ((wind, 8, "fixed"), (pan, 14, "reference-flow-midpoint")):
        result = json.loads(report.read_text())
        checks = result["repeat_max_rgb_and_changed_pixels"]
        if (
            result["method"] != method
            or result["series"] != "d-ford"
            or result["frame_ids"] != list(range(count))
        ):
            raise ValueError(f"Unexpected clip {report}")
        if checks != [[i, 0, 0] for i in range(count)]:
            raise ValueError("Missing or unequal repeat frames")
        for key in ("willow", "grass", "view"):
            values = result["regions"][key]
            rows.append([values[label]["hf_mean"] for label in ("ref", "prior", "pick")])
    return rows


def build(pairs, sweep, out, notes, stats=None):
    scenes, groups, photos = collect(pairs, sweep, notes)
    converter = shutil.which("magick") or shutil.which("convert")
    if not converter:
        raise ValueError("ImageMagick is required for JPEG presentation copies")
    images = []
    for _, path, w, h in photos:
        binary = subprocess.check_output(
            [
                converter,
                "-limit",
                "thread",
                "1",
                str(path),
                "-strip",
                "-sampling-factor",
                "4:4:4",
                "-quality",
                "88",
                "JPEG:-",
            ]
        )
        images.append("data:image/jpeg;base64," + base64.b64encode(binary).decode("ascii"))
    src = (HERE / "page.html").read_text()
    data = json.dumps(
        dict(scenes=scenes, groups=groups, imgs=images, stats=stats),
        ensure_ascii=False,
        separators=(",", ":"),
    ).replace("<", "\\u003c")
    out.write_text(src.replace("/*REVIEW_DATA*/", data), encoding="utf-8")
    print(
        len(scenes),
        "pairs,",
        sum(len(g["shots"]) for g in groups),
        "trials,",
        out.stat().st_size,
        "bytes",
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("pairs", type=Path)
    cli.add_argument("sweep", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--notes", type=Path)
    cli.add_argument("--evidence", type=Path, help="Save the selection and SHA-256 of original frames")
    cli.add_argument("--motion", nargs=2, type=Path, metavar=("FIXED_JSON", "PAN_JSON"))
    args = cli.parse_args()
    if args.evidence:
        info = evidence(args.pairs, args.sweep)
        args.evidence.write_text(json.dumps(info, indent=2) + "\n")
    build(
        args.pairs,
        args.sweep,
        args.output,
        json.loads(args.notes.read_text()) if args.notes else {},
        movement_stats(*args.motion) if args.motion else None,
    )
