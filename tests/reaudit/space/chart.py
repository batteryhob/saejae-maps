"""Optional review sheet from the same grids. Pillow and Noto Sans CJK KR (Linux)."""
import json
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

INK = "#14313C"
GRAY = "#51636D"
TEAL = "#007769"
ORANGE = "#C45418"
EDGE = "#7888A0"
LIGHT = "#F7F9FA"
COLORS = (ORANGE, EDGE, TEAL)
FONT = Path("/usr/share/fonts/opentype/noto")
NUMERAL = {3: "아홉", 4: "열두", 5: "열다섯"}


@lru_cache(maxsize=32)
def face(size, bold):
    weight = "Bold" if bold else "Regular"
    return ImageFont.truetype(str(FONT/f"NotoSansCJK-{weight}.ttc"), size, index=1)


def portions(item):
    return (item["walkable_m2"] - item["off_main_m2"],
            item["off_main_m2"] - item["off_main_gt6_m2"], item["off_main_gt6_m2"])


def chart(directory, report, path, away_fn):
    stages = report["stages"]
    count = len(stages)
    image = Image.new("RGB", (50+835*count, 2340), LIGHT)
    draw = ImageDraw.Draw(image)

    def label(x, y, text, size, color=INK, bold=False, align="l"):
        draw.text((x, y), text, color, font=face(size, bold), anchor=align+"m")

    def blocks(x, y, item, scale):
        edge = x
        for color, value in zip(COLORS, portions(item)):
            right = edge + value*scale
            draw.rectangle((round(edge), y, round(right)-1, y+14), color)
            edge = right

    fields = report["fields"]
    scale = min(0.75, min(min(432/w, 540/h) for w, h in (f["bounds_m"] for f in fields.values())))
    step = round(100 * scale)

    def plan(x, y, key):
        # z increases down the page. All maps share one scale.
        meta = json.loads((directory / f"{key}.json").read_text(encoding="utf-8"))
        blob = (directory / f"{key}.bin").read_bytes()
        width, depth = meta["size"]
        on = {(n % width, n // width) for n, f in enumerate(blob) if f & 16}
        walk = {(n % width, n // width) for n, f in enumerate(blob) if f & 8}
        away = away_fn(walk-on, on, 6)
        cell = meta["cell_m"] * scale
        w, h = [round(side*scale) for side in meta["bounds_m"]]
        left, top = x+(442-w)//2, y+(548-h)//2
        draw.rectangle((left, top, left+w, top+h), "#F3F6F7", "#BED0D4", width=2)
        for offset in range(step, w-1, step):
            draw.line((left+offset, top, left+offset, top+h), "#DFE7EA")
        for offset in range(step, h-1, step):
            draw.line((left, top+offset, left+w, top+offset), "#DFE7EA")
        for i, j in walk:
            color = ORANGE if (i, j) in on else TEAL if (i, j) in away else EDGE
            x0, y0 = left+round(i*cell), top+round(j*cell)
            # Wide maps can shrink a cell below 1 px. It still gets one pixel.
            draw.rectangle((x0, y0, max(x0, left+round((i+1)*cell)-1),
                            max(y0, top+round((j+1)*cell)-1)), color)

    def signed(value):
        return f"{value:+.1%}".replace("-", "−")

    change = stages[str(count)]["walkable_m2"] / stages[str(count-1)]["walkable_m2"] - 1
    draw.rectangle((0, 0, image.width, 212), INK)
    label(54, 43, f"문경새재    /    그레이박스 공간 검수     01 – 0{count}", 25, "#B8D7D1", True)
    label(50, 111, f"같은 축척으로 본 {NUMERAL[count]} 탐험맵", 58, "white", True)
    label(54, 178, "1.5 m 격자에서 추정한 보행 면적    ·    북쪽이 위    ·    옅은 눈금 한 칸은 100 m × 100 m", 26, "#D3E5EA")
    label(image.width-60, 63, f"{count-1} → {count}스테이지 보행 면적", 26, "#D3E5EA", True, "r")
    label(image.width-60, 139, signed(change), 68, "white", True, "r")
    for x, color, text in zip((56, 591, 1132), COLORS, ("주동선에 쓰인 바닥과 벽 띠", "그 바깥 6 m 이내", "그 바깥 6 m 초과")):
        draw.rectangle((x, 250, x+27, 277), color)
        label(x+44, 263, text, 28, INK, True)
    maximum = max(f["walkable_m2"] for f in fields.values())
    for col, stage in enumerate(stages):
        x = 36 + col*835
        total = stages[stage]
        label(x+14, 346, stage+"스테이지", 36, INK, True)
        label(x+794, 346, f'{total["walkable_m2"]:,.0f} m²', 38, INK, True, "r")
        blocks(x+16, 388, total, 780/max(t["walkable_m2"] for t in stages.values()))
        for row, key in enumerate(k for k, f in fields.items() if str(f["stage"]) == stage):
            y = 429 + row*585
            item = fields[key]
            draw.rounded_rectangle((x, y, x+810, y+566), 16, fill="white", outline="#D4E1E3", width=2)
            plan(x+6, y+9, key)
            tx = x+473
            label(tx, y+67, key.upper()+"   "+item["title"], 34, INK, True)
            b = item["bounds_m"]
            label(tx, y+122, f'외곽   {b[0]:.0f} × {b[1]:.0f} m', 24, GRAY)
            label(tx, y+206, "추정 보행 면적", 24, GRAY, True)
            label(tx, y+266, f'{item["walkable_m2"]:,.0f} m²', 46, INK, True)
            blocks(tx, y+314, item, 300/maximum)
            for i, (name, value, color) in enumerate(zip(("주동선", "밖 ≤6 m", "밖 >6 m"), portions(item), COLORS)):
                mid = y+381+54*i
                draw.rectangle((tx, mid-10, tx+18, mid+8), color)
                label(tx+30, mid, name, 23, GRAY)
                label(x+778, mid, f"{value:,.0f} m²", 25, INK, True, "r")
    label(52, 2223, "주동선은 main 경로가 참조한 바닥 전체와 벽의 발치·정상 띠를 합친 범위다. 거리는 수평으로 잰다.", 25, GRAY)
    label(52, 2271, "등반면과 다리 자체는 제외한다. 보행 가능성은 경사로 추정하며 실제 이동·발견 여부는 별도 검수한다.", 25, GRAY)
    label(52, 2310, "Godot  "+report["engine"]+"    /    runtime  "+report["runtime"][:16]+"    /    면적은 항목별 반올림", 20, GRAY)
    with path.open("xb") as f:
        image.save(f, "PNG")
