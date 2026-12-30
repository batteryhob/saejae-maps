"""하층 장부의 young을 비운다. 성목을 줄여 세운 나무라 다시 심지 않는다. 관목은 art/shared/shrubs의 제 모델로 따로 심는다."""
import json
import struct


def _spot(row):
    """뿌리의 열쇠. 게임처럼 float32로 견준다."""
    return struct.pack("<ff", *row)


def _write(path, data):
    tail = "\n" if path.read_text().endswith("\n") else ""
    path.write_text(json.dumps(data, separators=(",", ":"), allow_nan=False) + tail)


def drop_young(game, m):
    """프로젝트 사본 game에서 맵 m의 young과, 그 나무를 옮기거나 기울이던 행을 지운다. 비운 그루 수를 돌려준다.

    지울 행이 없는 파일은 다시 쓰지 않는다. 빈 배열은 남긴다. stand.gd가 이 열쇠를 읽는다."""
    art = game / "art"
    edge = art / "shared/edge" / f"{m}.json"
    plan = json.loads(edge.read_text())
    gone = {_spot(row[1:3]) for row in plan["young"]}
    if not gone:
        return 0
    count, plan["young"] = len(plan["young"]), []
    _write(edge, plan)
    for path, table in ((art / "shared/groves" / f"{m}.json", None), (art / m / "clearance.json", "trees")):
        data = json.loads(path.read_text())
        rows = data[table] if table else data
        left = [row for row in rows if _spot(row[:2]) not in gone]
        if len(left) < len(rows):
            rows[:] = left
            _write(path, data)
    return count
