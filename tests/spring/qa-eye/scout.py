"""Imported QA-only sampling and shortlist from tests/viewpoints/scout.py."""
import json
import math


def samples(route, path, step):
    prev = None
    with path.open(encoding="utf-8") as f:
        for line in f:
            frame = json.loads(line)
            if (frame.get("state") != "ground" or not frame.get("on_floor")
                    or not frame.get("floor") or not frame["map"]):
                continue
            if (prev and prev["map"] == frame["map"] and prev["floor"] == frame["floor"]
                    and math.dist(prev["pos"], frame["pos"]) < step):
                continue
            prev = frame
            yield " ".join(map(str, [route, frame["map"], frame["tick"], frame["floor"],
                                     *[round(t, 3) for t in frame["pos"]], round(frame["cam_yaw"], 2)]))


def directions(s, values):
    def band(t):
        return 0 if t < 15 else (1 if t < 55 else (2 if t < 135 else 3))

    def ray(i):
        return values[i % 72]

    def distance(t):
        return t if t > 0 else 540

    # These are sampling preferences of the stage one experiment, not requirements.
    for index in range(72):
        mid = [j for i in range(-2, 3) for j in ray(index+i)[:3]]
        side = [j for i in (-8, -7, 7, 8) for j in ray(index+i)[:3]]
        top = [ray(index+i)[4] for i in range(-3, 4)]
        if any(0 < k < 7 for k in ray(index+36)[2:4]):
            continue
        if mid.count(-1) > 5 or min(map(distance, mid)) < 24:
            continue
        far = sum(q >= 100 for q in mid)
        near = sum(2 < q < 75 for q in side)
        layers = len({band(t) for t in side+mid if t > 0})
        reach = sum(math.log2(min(distance(t), 300)/20) for t in mid)/len(mid)
        score = reach + far*0.095 + near*0.033 + layers*0.24 + top.count(-1)*0.055
        yield score, index*5-180, s, ray(index)


def choose(field, data):
    rankings = sorted([candidate for line in data.read_text().splitlines()
                       for candidate in directions(*json.loads(line))], reverse=True)
    spots = []
    for _, degrees, s, _ in rankings:
        p = list(map(float, s[4:7]))
        if any(math.dist(p, x) < 36 for x in spots):
            continue
        spots.append(p)
        yield dict(map=field, id=f"{field}-s{len(spots)}", route=s[0], tick=int(s[2]), x=p[0],
                   y=p[1], z=p[2], yaw_deg=degrees, pitch_deg=-9, floor=s[3])
        if len(spots) >= 6:
            break
