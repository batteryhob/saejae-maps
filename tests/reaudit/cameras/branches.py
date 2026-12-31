"""Show related live frames from one validated capture in an offline comparison page."""
from pathlib import Path
from compare import STYLE,HINTS,NAMES,read,views,picture
import argparse

PAIRS={
 'a':[('같은 갈림의 기본 시점','fork','fork-control'),('왼쪽 길과 지류 쪽을 확인','west-check','east-check'),
      ('갈림 이후','stream','arena-approach'),('벽을 오른 뒤의 시야','high-rest','low-rest'),('윗마당의 단서','high-check','high-down')],
 'b':[('둘째 돌을 든 채 속마당에 진입','inner-entry','east-entry'),('같은 마당에서 출구를 정하기 전','crossing','east-crossing'),
      ('기본 시점과 반대편 확인','exit-rest','exit-check'),('서쪽 굽이와 동쪽 굽이','bend','east-bend'),
      ('복귀하는 길','return','east-return'),('다시 본길로','rejoin','east-rejoin')],
 'c':[('여우를 지나친 경우와 찾은 경우의 접근','hidden-approach','found-approach'),('동서 갈림','hidden-fork','found-fork'),
      ('지도를 열어 비교','hidden-atlas','found-atlas'),('지도 닫기','hidden-closed','found-closed'),('서쪽 확인','hidden-left','found-left')],
 'd':[('여울 접근','west-approach','east-approach'),('남쪽 여울에서 서편과 동편','west-south-rest','east-south-rest'),
      ('남쪽 지류 확인','west-south-check','east-south-check'),('가운데 전투터','west-pad','east-pad'),
      ('북쪽 여울에서 서편과 동편','west-north-rest','east-north-rest'),('북쪽 약초 확인','west-north-check','east-north-check'),
      ('북쪽 합류','west-rejoin','east-rejoin')],
 'e':[('같은 갈림에서 주벽과 보행 선택','fork','walk-fork'),('벽으로 접근하거나 돌아서 걷기','wall-approach','walk-bend'),
      ('주벽 아래의 위 보기와 산삼 방면 위 보기','look-up','ginseng-up'),('매달린 상태의 기본 시점과 위 보기','hang','hang-up'),
      ('산삼 직전 7번 턱의 기본 시점과 위 보기','ledge7','ledge7-up'),('오른쪽 위의 외곽과 산삼 턱 도착','ledge7-right','ginseng-ledge'),
      ('정상과 윗굽이','rim','overlook'),('오른쪽을 본 뒤 아래를 확인','turn','down')],
 'f':[('관문 앞에서 마른 골로 내려가기','court','gully'),('곶감 회수 전후','fruit','fruit-taken'),
      ('성문 앞 터 출발과 복귀','court','return'),('낙차 약 22m 전에서 진행 방향으로 회전','lip-approach-rest','lip-approach-check'),
      ('낙차 약 7m 전에서 진행 방향으로 회전','lip','lip-ahead'),('내려다보기와 가장자리 접근','lip-down','edge'),
      ('가장자리에서 두 번 내려다보기','edge-down','edge-deep'),('낙차 직전과 착지 후','edge','landed')]
}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',required=True,type=Path)
    parser.add_argument('--fields',nargs='+',choices=NAMES)
    args=parser.parse_args()
    base=args.out.resolve()
    data=read(base)
    fields=args.fields or sorted(data['fields'])
    if data['errors']:
        raise ValueError('Resolve replay errors first')
    lines=['<!doctype html><html lang="ko"><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1">',
        '<title>갈림과 복귀 · 문경새재</title><style>'+STYLE+'</style><body><h1>갈림과 복귀</h1>',
        '<p>자동 패드 입력으로 재생한 같은 빌드의 플레이 화면이다. 시야가 열린 것만으로 처음 온 사람이 길을 발견한다고 판정하지 않는다.</p>',
        '<nav>'+''.join(f'<a href="#{f}">{f.upper()} {NAMES[f]}</a>' for f in fields)+'<a href="index.html">전체 화면</a></nav>']
    for f in fields:
        lines.append(f'<h2 id="{f}">{f.upper()}　{NAMES[f]}</h2><p>{HINTS[f]}</p>')
        pics={v['label']:v for v in views(data['fields'][f])}
        pairs=PAIRS[f].copy()
        if 'd-west-south-line' in pics:
            pairs.insert(1,('남쪽 같은 진행선 z = 97m','west-south-line','east-south-line'))
            pairs.insert(5,('북쪽 같은 진행선 z = −14m','west-north-line','east-north-line'))
        for title,a,b in pairs:
            lines.append(f'<article><h3>{title}</h3><div class="pair">')
            for label in (a,b):
                name=f+'-'+label
                lines.append(picture(base,base/(name+'.png'),pics[name],name))
            lines.append('</div></article>')
    (base/'branches.html').write_text('\n'.join(lines+['</body></html>']),encoding='utf-8')


if __name__=='__main__':
    main()
