"""Static D ledger × tile ownership census. No renderer or project writes."""
from collections import Counter
import hashlib,json,sys
from pathlib import Path
import numpy as np
game=Path(sys.argv[1])
field=(game/'art/d/field.gd').read_bytes()
ledger=(game/'art/d/site/ledger.json').read_bytes()
for test in ('Rect2(-240,-432,474,726)','TILE = 10','range(-13,14)','range(-5,5)','range(-9,6)','*5.+Vector2(2.5,2.5)','distance_to(Vector2(center))>10.41','delta.length()>10.41 and delta.length()<39.0','d>10.41 and d<39.0','RECT.intersects','if far or (lod==2 and width<.91)'):
    assert test in field.decode(),test
catalog=Counter()
roots=[]
bad=[]
cells=Counter()
for key,rows in json.loads(ledger).items():
    x,z=map(int,key.split(','))
    for row in rows:
        k,px,pz=row[:3]
        if k in ('stream','shard','slab','gravel','talus','bedrock','tor'):continue
        catalog[k]+=1
        if not (-240<=px<234 and -432<=pz<294 and int(px//10)==x and int(pz//10)==z):
            bad.append(row)
        roots.append((px,pz))
        cells[(x,z)]+=1
assert set(catalog)<={'oak','birch','pine','deciduous','willow','zelkova','hornbeam'},catalog
positions=np.array([(x,z) for x in range(-24,24) for z in range(-44,30)],np.float32)
xx,zz=np.array(list(cells),np.float32).T
count=np.array(list(cells.values()),np.int64)
ax=np.floor(xx/5.)
az=np.floor(zz/5.)
valid=(-5<=ax)&(ax<5)&(-9<=az)&(az<6)
ok=(-24<=xx)&(xx<24)&(-44<=zz)&(zz<30)
enclosed=(-24<=xx)&(xx<23)&(-43<=zz)&(zz<29)
stats=Counter()
bounds=[]
min_delta=100.
for offset in range(0,len(positions),120):
    cx,cz=positions[offset:offset+120].T
    dx=xx[None,:]-cx[:,None]
    dz=zz[None,:]-cz[:,None]
    rx=ax[None,:]*5+2.5-cx[:,None]
    rz=az[None,:]*5+2.5-cz[:,None]
    d=np.sqrt(rx**2+rz**2)
    cell2=dx**2+dz**2
    distance=np.maximum(np.abs(dx),np.abs(dz))
    region=d<39.
    local=(d<=10.41)&(distance<=13)&ok[None,:]
    remote=(d>10.41)&region&valid[None,:]
    oldlocal=(cell2<=100)&enclosed[None,:]
    oldremote=(d>12.7)&(d<34.)&valid[None,:]
    checks={
        'region':region,
        'overlap':local&remote,
        'gap':region&~(local|remote),
        'near_outside':(cell2<=9)&~local,
        'oldoverlap':oldlocal&oldremote,
        'oldgap':(d<34.)&~(oldlocal|oldremote),
        'oldbeltgap':(d<=12.7)&~(oldlocal|oldremote),
    }
    for key,mask in checks.items():
        stats[key]+=int(mask.sum(axis=0)@count)
        stats[key+'_centers']+=int(np.any(mask,axis=1).sum())
    bounds.append(int(distance[local].max()))
    min_delta=min(min_delta,float(np.abs(d-10.41).min()))
print(f'원장 교목 {len(roots):,}그루, {len(cells):,}개 타일, 플레이어 타일 {len(positions):,}개 전수 조합. 같은 뿌리 좌표 {len(roots)-len(set(roots))}건, 경계·키 오류 {len(bad)}건.')
print(f'개선판은 블록 중심 거리 <39 내 {stats["region"]:,}조합에서 중복 {stats["overlap"]}건, 누락 {stats["gap"]}건, 근·중경(거리 제곱 ≤9)이 원경에 배정된 사례 {stats["near_outside"]}건.')
print(f'같은 원장에 이전 판정(<34, 반경 10셀 및 원경 블록 >12.7)을 적용하면 중복 {stats["oldoverlap"]:,}건({stats["oldoverlap_centers"]:,}시점), 안쪽 빈 구간 {stats["oldbeltgap"]:,}건({stats["oldbeltgap_centers"]:,}시점).')
print(f'10.41 경계의 양쪽 판정이 일치한다. 동적 범위에서 가장 큰 축 차이는 {max(bounds)}셀로 탐색 ±13셀 안이다. 실제 블록 거리와 문턱의 최소 차이는 {min_delta:.5f}셀이다. 추가 변경이 필요하지 않다.')
print('분모는 뿌리 × 플레이어 타일의 경우 수다. 원경 상한 밖, 전망대 수동 식재, 바위, 렌더링 가림은 제외했다. 별도 렌더 없이 원장과 코드의 활성 규칙을 계산했다.')
print('원장',dict(catalog))
print('field.gd',hashlib.sha256(field).hexdigest())
print('ledger.json',hashlib.sha256(ledger).hexdigest())
assert not (stats['overlap'] or stats['gap'] or stats['near_outside'] or bad)
