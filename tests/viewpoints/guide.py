"""Generate an offline, mobile-friendly composition guide from approved areas and screenshots."""
from html import escape
from pathlib import Path
import argparse
import base64
import json

HEADER = """<!doctype html>
<html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>문경새재 · 조망점과 시야</title>
<style>
*{box-sizing:border-box}body{margin:0 auto;background:#111b20;color:#f6f5ee;font:16px/1.65 system-ui,sans-serif;max-width:1060px;word-break:keep-all}header,article,footer{margin:1rem 4vw}header{padding-top:2rem}h1,h2{line-height:1.26;letter-spacing:-.04em}small,em{color:#8fdbca;font-style:normal}nav{background:#111b20ed;padding:.6rem 4vw;position:sticky;top:0;z-index:3;line-height:2}nav a{margin-right:.9rem;white-space:nowrap}a{color:#aedfd4}input{width:1.1rem;height:1.1rem;accent-color:#69d4c0;vertical-align:middle}label{cursor:pointer;white-space:nowrap}article{scroll-margin:7.8rem;border-top:1px solid #425457;padding:1.2rem 0}figure{position:relative;margin:0}img{width:100%;display:block}figure span{position:absolute;background:#f4c45312;border:2px solid #fed86b;box-shadow:0 0 0 1px #342915;pointer-events:none}span i,b{font-size:.84rem;line-height:1.4;padding:.1em .45em;margin-right:.45em;background:#fed86b;color:#292219;font-style:normal;font-weight:700}span i{position:absolute;top:0;left:0}body:has(#boxes:not(:checked)) figure span{display:none}code{font-size:.85em;color:#aabfca}footer{padding-bottom:2em}
</style>
<body><header><small>문경새재　/　지형 검수</small><h1>조망점과 시야</h1>
<p>노란 선은 이 카메라에서 확인할 범위야. 표시를 껐다 켜며 능선과 샛길의 모양을 비교할 수 있어.</p></header>
<nav><label><input id="boxes" type="checkbox" checked> 시야 표시</label>&emsp;"""


def build(rows, folder, embed=False):
    scenes = [r for r in rows if r.get("reserve")]
    if not scenes:
        raise ValueError("Provide at least one annotated vista")
    sections = [HEADER]
    for r in scenes:
        name = escape(r["id"])
        sections.append(f'<a href="#{name}">{name}</a>')
    sections.append('</nav>')
    for r in scenes:
        name = escape(r["id"])
        src = name+".png"
        f = folder/(r["id"]+".png")
        if f.resolve().parent != folder.resolve() or not f.is_file():
            raise ValueError("Missing or invalid view "+name)
        if embed:
            src = "data:image/png;base64,"+base64.b64encode(f.read_bytes()).decode("ascii")
        parts = [f'<article id="{name}"><small>{escape(r["route"])}　/　{int(r["tick"]):,}틱　/　{escape(r["floor"])}</small>',
                 f'<h2>{escape(r.get("label",r["map"]))} · {name}</h2><p>{escape(r["basis"])}</p>',
                 f'<figure><img src="{src}" alt="{name} 게임 카메라">']
        notes = []
        for i, area in enumerate(r["reserve"],1):
            x,y,x2,y2 = area["rect"]
            if not (0 <= x < x2 <= 1 and 0 <= y < y2 <= 1):
                raise ValueError("Invalid area in "+name)
            parts.append(f'<span style="left:{x:.4%};top:{y:.4%};width:{x2-x:.4%};height:{y2-y:.4%}"><i>{i}</i></span>')
            notes.append(f'<p><b>{i}</b> {escape(area["why"])}</p>')
        parts.append('</figure>')
        parts.extend(notes)
        parts.append(f'<p><em>가장자리</em>　{escape(r["edge"])}</p>')
        parts.append(f'<code>XYZ　{r["x"]}　{r["y"]}　{r["z"]}　 /　 yaw {r["yaw_deg"]}°　 pitch {r["pitch_deg"]}°</code></article>')
        sections.extend(parts)
    sections.append('<footer>고정 관찰점 · Godot · 1280 × 720<br>실제 이동으로 도착한 자리에서 방향을 다시 맞춘 화면이야. 시야 표시는 장식 배치 뒤 재확인할 부분을 뜻해. 충돌 경계나 이동 제한은 별도로 확인해.</footer></body></html>')
    return "\n".join(sections)+"\n"


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--cases",type=Path,default=Path(__file__).with_name("vistas.json"))
    p.add_argument("--photos",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    p.add_argument("--embed",action="store_true")
    args = p.parse_args()
    if not args.embed and args.photos.resolve() != args.out.resolve().parent:
        p.error("Place HTML beside the PNG files or use --embed")
    page = build(json.loads(args.cases.read_text(encoding="utf-8")), args.photos, args.embed)
    with args.out.open("x", encoding="utf-8") as file:
        file.write(page)
