"""Generate local raw-frame review pages and an auditable camera/anchor CSV. No image edits."""
import argparse
import csv
import hashlib
import html
import json
import math
import os
from pathlib import Path
from urllib.parse import quote

NAMES={'a':'감돌벼루','b':'도래골','c':'송곳니재','d':'너럭여울','e':'겹굽이벼랑','f':'감투바위재'}
HINTS={
'a':'갈림에서 전투터로 들어가는 길과 지류를 구별할 수 있는가. 큰벼루 등반 후 윗마당의 존재를 암시하는 지형이 보이는가.',
'b':'두 번째 돌을 들고 속마당을 통과할 때 출구로 이어지는 바닥이 어디서 끊기거나 다시 보이는가.',
'c':'여우 전후 두 핀과 안개를 구별한다. 서쪽으로 돌아봤을 때 전투터나 곶감으로 이어지는 길을 읽을 수 있는가.',
'd':'남쪽의 지류 선택과 북쪽의 약초 발견을 서로 다른 갈림에서 비교한다. 어느 쪽이든 같은 장면만 보이는가.',
'e':'보행 갈림과 벽 아래에서 올려다보는 방향, 산삼 턱, 윗굽이 이후 새로 보이는 단서를 점검한다.',
'f':'곶감 회수 후 돌아가는 시점과 낙차 직전의 기본 시점 및 내려다보기를 구별한다. 뛰기 전에 착지점을 읽을 수 있는가.'}

STYLE="""*{box-sizing:border-box}body{margin:0 auto;padding:1.6rem;max-width:1740px;background:#12181e;color:#edf1f0;font:16px/1.6 sans-serif}
p,h1,h2,h3{margin:.5rem 0} header{max-width:1000px} nav{position:sticky;top:0;padding:12px;background:#1a2229;z-index:1}
a{color:#8bd5c8;text-decoration:none}a:hover{color:white}article{padding:1.1rem 0;border-bottom:1px solid #3c4650}nav a{margin-right:1rem}
.pair{display:flex;gap:14px}figure{margin:0;flex:1;min-width:0}img{width:100%;height:auto;display:block}figcaption,small{font-size:.87rem;color:#c0ccd4}
h2{scroll-margin:4rem;margin-top:3rem}details{margin-top:8px}summary{cursor:pointer;color:#a6d8d0}code{color:#9ed2c7;font-variant-numeric:tabular-nums}
@media (max-width:850px){.pair{display:block}body{padding:1rem}figure{margin-bottom:1rem}nav{font-size:.88rem}}"""


def read(path):
    report=json.loads((path/'report.json').read_text())
    return report


def views(group):
    return [v for run in group['runs'].values() for v in run['views']]


def check(path,v):
    if v.get('sha256')!=hashlib.sha256(path.read_bytes()).hexdigest():
        raise ValueError(f'Frame has changed {path}')


def caption(v):
    pos=', '.join(f'{x:.2f}' for x in v['origin'])
    gaze=f"수평 {v['yaw_deg']:.1f}° · 상하 {v['pitch_deg']:.1f}°"
    when=f"입력 {v['tick']}틱 · " if 'tick' in v else '진단용 고정 카메라 · '
    target='지도 확대 중' if v.get('full') else (
       '화면 안에서 지형에 가리지 않은 점　'+(', '.join(k for k,t in v['targets'].items() if t['framed_clear']) or '없음'))
    faces=[]
    for key,face in v.get('faces',{}).items():
        faces.append(f"{key} {face['reached']}/{face['framed']}/{len(face['samples'])}")
    extra='<br>돌출면 도달 / 화면 안 / 전체　'+', '.join(faces) if faces else ''
    return f'{when}{gaze}　({pos})<br>{html.escape(target)}'+extra


def picture(out,path,row,tag):
    check(path,row)
    url=quote(os.path.relpath(path,out))
    return (f'<figure><a href="{url}"><img width="1280" height="720" loading="lazy" src="{url}" alt="{html.escape(row["label"])}"></a>'
            f'<figcaption><code>{tag}</code>　{caption(row)}</figcaption></figure>')


def delta(b,a):
    distance=math.dist(b['origin'],a['origin'])
    yaw=abs((a['yaw_deg']-b['yaw_deg']+180)%360-180)
    pitch=abs(a['pitch_deg']-b['pitch_deg'])
    plus=[]; minus=[]
    for key in b['targets']:
        tb=b['targets'][key]; ta=a['targets'][key]
        if tb['framed_clear']!=ta['framed_clear']:
            (plus if ta['framed_clear'] else minus).append(key)
    msg=f'카메라 차이 {distance:.3f}m · 수평 {yaw:.2f}° · 상하 {pitch:.2f}°'
    if a['sha256']==b['sha256']:
        msg+=' · 같은 PNG'
    if plus:
        msg+=' · 들어옴 '+', '.join(plus)
    if minus:
        msg+=' · 빠짐 '+', '.join(minus)
    return '<small>'+html.escape(msg)+'</small>'


def anchor_rows(field,kind,v,writer):
    for name,p in v['targets'].items():
        px,py=p.get('pixel',['',''])
        writer.writerow([field,kind,v['label'],v.get('tick',''),*v['origin'],v['yaw_deg'],v['pitch_deg'],v['fov'],
            v.get('full',False),name,*p['point'],p['in_frame'],p['clear'],p['framed_clear'],px,py,p.get('blocker',''),p.get('gap_m','')])


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--before',type=Path)
    parser.add_argument('--out',type=Path,required=True,help='Capture output folder with report.json')
    parser.add_argument('--fields',nargs='+',choices=NAMES)
    args=parser.parse_args()
    out=args.out.resolve()
    curr=read(out)
    old=read(args.before) if args.before else None
    if old and (old['runtime']!=curr.get('baseline') or old['godot']!=curr['godot']):
        raise ValueError('Run candidate using --before with same engine')
    fields=args.fields or sorted(curr['fields'])
    if curr.get('errors'):
        raise ValueError('Resolve replay errors before comparison')
    body=['<!doctype html><html lang="ko"><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1">',
          '<title>문경새재 · 분기 시점 검수</title><style>'+STYLE+'</style><body><header><h1>문경새재 · 분기 시점 검수</h1>',
          f"<p>{'기준 '+old['runtime'][:12]+' → 후보 ' if old else '측정판 '}{curr['runtime'][:12]} · Godot {curr['godot']}</p>",
          '<p>패드 입력을 자동으로 재생해 촬영했다. 화면을 누르면 원본이 열린다. 고정 카메라 장면은 플레이어와 HUD를 숨기며, 기본 배치에서 지형의 변화를 확인하는 데만 쓴다.</p>',
          '<p>표시점은 시야와 지형 충돌만 고려한다. 실제 사람의 관심, 숨은 물건의 식별, 수관의 가림, 초행 선택은 별도로 검증해야 한다.</p></header>',
          '<nav>'+''.join(f'<a href="#{f}">{f.upper()} {NAMES[f]}</a>' for f in fields)+'<a href="rays.csv">측정표</a></nav>']
    with (out/'rays.csv').open('w',encoding='utf-8-sig',newline='') as stream:
        writer=csv.writer(stream)
        writer.writerow('map mode label tick camera_x camera_y camera_z yaw_deg pitch_deg fov_deg atlas target target_x target_y target_z in_frame ray_clear both pixel_x pixel_y blocker gap_m'.split())
        for field in fields:
            g=curr['fields'][field]
            ref=old['fields'][field] if old else None
            body+= [f'<h2 id="{field}">{field.upper()}　{NAMES[field]}</h2>',f'<p>{HINTS[field]}</p>']
            current=views(g)
            prev={v['label']:v for v in views(ref)} if ref else {}
            fixed={v['label']:v for v in g.get('fixed',[])}
            prevfixed={v['label']:v for v in ref.get('fixed',[])} if ref else {}
            if not current and not fixed:
                raise ValueError(f'No recordings found in {field}')
            for v in (current or list(fixed.values())):
                key=v['label']
                fn=key+'.png'
                body.append(f'<article><h3>{html.escape(key)}</h3>')
                if current:
                    anchor_rows(field,'play',v,writer)
                    body.append('<div class="pair">')
                    if ref:
                        body.append(picture(out,args.before/fn,prev[key],'기준'))
                    body.append(picture(out,out/fn,v,'후보' if ref else '입력 재생'))
                    body.append('</div>')
                    if ref:
                        body.append(delta(prev[key],v))
                if key in fixed:
                    anchor_rows(field,'fixed',fixed[key],writer)
                    if current:
                        body.append('<details><summary>동일 좌표에서 본 지형</summary>')
                    body.append('<div class="pair">')
                    if ref:
                        body.append(picture(out,args.before/'fixed'/fn,prevfixed[key],'기준'))
                    body.append(picture(out,out/'fixed'/fn,fixed[key],'후보' if ref else '기준 좌표'))
                    body.append('</div>')
                    if ref:
                        body.append(delta(prevfixed[key],fixed[key]))
                    if 'crown_meshes' in fixed[key]:
                        meshes=fixed[key]['crown_meshes']
                        if not meshes:
                            body.append('<small>수관 대역 없음 · 수관 간섭 미검증</small>')
                        elif 'no_crown' in fixed[key]:
                            signature=fixed[key]['no_crown']
                            bare=dict(fixed[key],sha256=signature)
                            body.append('<details><summary>수관 대역 유무 비교</summary><div class="pair">')
                            body.append(picture(out,out/'fixed'/fn,fixed[key],'수관 있음'))
                            body.append(picture(out,out/'fixed'/(key+'-bare.png'),bare,'수관만 숨김'))
                            body.append('</div>')
                            if signature==fixed[key]['sha256']:
                                body.append('<small>수관을 숨긴 뒤 PNG 동일</small>')
                            body.append('</details>')
                    if current:
                        body.append('</details>')
                body.append('</article>')
    (out/'index.html').write_text('\n'.join(body+['</body></html>']),encoding='utf-8')


if __name__=='__main__':
    main()
