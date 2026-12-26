#!/usr/bin/env python3
"""Generate a standalone, scaled QA drawing from capture.py --tilt metadata."""
import argparse
import html
import json
from pathlib import Path
import re


def draw(src, name, dst):
    data = json.loads(src.read_text(encoding='utf-8'))
    key = data['map']
    net = data['design']
    box = [float(t) for t in re.findall(r'-?\d+(?:\.\d+)?', data['clipping_aabb'])]
    x, y, z, width, height, depth = box
    size = data['north']['size']
    s = 840/size
    cx, cz = x+width/2, z+depth/2
    assert data['north']['up'] == '(0.0, 0.0, -1.0)' and data['aspect'] == 1
    def coords(p):
        return (480+(p[0]-cx)*s,520+(p[1]-cz)*s)
    def path(seq):
        return ' '.join('%.2f,%.2f'%coords(p) for p in seq)
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="960" height="1180" viewBox="0 0 960 1180">',
           f'<title>{html.escape(name)} 설계도</title>',
           '<style>text{font-family:"Noto Sans CJK KR","Apple SD Gothic Neo",sans-serif;fill:#173734;font-size:23px}.cap{font-size:18px}.tag{font-size:18px;font-weight:bold;paint-order:stroke;stroke:#f6f5ee;stroke-width:6px;stroke-linejoin:round}</style>',
           '<rect width="960" height="1180" fill="#f6f5ee"/>',
           f'<text x="50" y="58" style="font-size:32px;font-weight:bold">02 · {key.upper()}　{html.escape(name)}</text>',
           f'<text x="905" y="56" text-anchor="end">{width:.0f} × {depth:.0f} m　지면 {y:.0f}–{y+height:.0f} m</text>',
           '<path d="M50 85H910 M50 948H910" stroke="#9caaa8"/>']
    for i in range(-10,11):
        u,v = coords((i*100,i*100))
        if 62<u<898:out.append(f'<path d="M{u:.2f} 100V940" stroke="#d7e0da"/>')
        if 105<v<937:out.append(f'<path d="M60 {v:.2f}H900" stroke="#d7e0da"/>')
    out+=['<text x="836" y="139" text-anchor="middle" style="font-size:21px;font-weight:bold">N</text>',
          '<path d="M836 150l14 46-14-10-14 10z" fill="#174640"/>',
          f'<path d="M58 914v9h{100*s:.2f}v-9" fill="none" stroke="#173734" stroke-width="3"/>',
          '<text x="58" y="904" class="cap">100 m</text>']
    main={i for r in net['routes'] if r['kind']=='main' for i in r['via']}
    walk={i for r in net['routes'] if r['kind']=='return' for i in r['via']}
    colors=['#077167','#b55b10','#6e62a1','#243c55','#558a97']
    for key2,row in net['floors'].items():
        if row['closed']:
            out.append(f'<polygon points="{path(row["points"])}" fill="#c6dcd5" stroke="#427b70" stroke-width="2"><title>{key2}</title></polygon>')
    def line(key2,pts,c,w,style=''):
        out.append(f'<polyline points="{path(pts)}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" {style}><title>{key2}</title></polyline>')
    for priority in [2,1,0]:
        for n,r in net['floors'].items():
            if r['closed'] or (0 if n in main else 1 if n in walk else 2)!=priority: continue
            line(n,r['points'],colors[priority],6 if not priority else 5,'stroke-dasharray="6 6"' if priority==2 else '')
    for n,pts in net['links'].items():line(n,pts,colors[4],10)
    for n,pts in net['walls'].items():
        line(n,pts,colors[3],12)
        line(n,pts,'#e1e9ed',5,'stroke-dasharray="1 9"')
    for n,row in net['props'].items():
        a,b=coords(row['point'])
        kind=row['kind']
        if kind in ('portal','start','gate'):
            txt={'start':'입구','BOSS':'1관'}.get(n,n)
            out.append(f'<circle cx="{a:g}" cy="{b:g}" r="8" fill="#142e2a"/><text class="tag" x="{a+14:g}" y="{b+6:g}">{txt}</text>')
        elif kind in ('prayer','stone','npc','fox') or n=='f_skirt':
            mark={'prayer':'굴','stone':'돌','npc':('적' if key=='d' else '장'),'fox':'여'}.get(kind,'옷')
            fill={'돌':'#7b477f','굴':'#174640','여':'#a44914'}.get(mark,'#414968')
            out.append(f'<g transform="translate({a:g} {b:g})"><title>{n}</title><circle r="14" fill="{fill}" stroke="#fff" stroke-width="2"/><text y="6" text-anchor="middle" style="fill:white;font-size:17px;font-weight:bold">{mark}</text></g>')
    for i,desc in enumerate(('주 등반로','보행 복귀로','곁길','절벽 기준선','다리')):
        xx=54+i*178
        if not net['links'] and i==4:continue
        dash='stroke-dasharray="6 5"' if i==2 else ''
        out.append(f'<path d="M{xx} 984h30" stroke="{colors[i]}" stroke-width="6" {dash}/><text x="{xx+40}" y="991" style="font-size:20px">{desc}</text>')
    out+=['<text x="54" y="1040" style="font-size:20px">굴　기도굴　　여　억새여우　　돌　소원성취돌　　장　장인　　적　중간보스　　옷　치마</text>',
          '<text x="54" y="1098" class="cap">정북 · 격자 100 m · 높이는 맵별 기준 · 옅은 면은 마당 · 선은 설계 중심선</text>',
          '<text x="54" y="1132" class="cap">통과 지점과 실제 걸은 궤적은 입력 기록에서 확인할 수 있다. 빈 곳의 통행 가능 여부는 별도다.</text></svg>']
    dst.write_text('\n'.join(out)+'\n',encoding='utf-8')


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('source',type=Path)
    p.add_argument('name')
    p.add_argument('output',type=Path)
    a=p.parse_args()
    draw(a.source,a.name,a.output)
