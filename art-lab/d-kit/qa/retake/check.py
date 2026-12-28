"""Reconcile D camera input logs against the earlier 60 Hz trajectory.
Logs record each retained render, not the intervening physics ticks.
"""
import csv,ast,json,math,sys
from pathlib import Path
base=Path(__file__).resolve().parent
result=Path(sys.argv[1]) if len(sys.argv)>1 else base/'results'
def match(a,b):
    return math.dist(ast.literal_eval(a),ast.literal_eval(b))
def read(p):
    data=p.read_text()
    assert 'ERROR:' not in data and 'DONE ' in data,p
    return [json.loads(k[4:]) for k in data.splitlines() if k.startswith('PAN ')]
for place,cut,start,rate,frames,still in [('falls',110,0,2,110,[0,60]),('streamside',400,310,2,88,[200,399]),('shelf',480,0,2,480,[240])]:
    ref=list(csv.DictReader((base/'reference'/(place+'.csv')).open()))
    for kind,idx in [('photo',still),('film',list(range(start,start+rate*frames,rate)))]:
        rows=read(result/(place+'-'+kind+'.log'))
        assert [x['i'] for x in rows]==idx
        # Forward camera poses must match the earlier survey. For reverse
        # input, independently run the *plain* game in the same direction.
        # The follow arm has memory. Don't assume a reversed video is a
        # physics replay. Compare angles both ways and report the offset.
        baseline={}
        if kind=='film':
            baseline={q['i']:q for q in read(result/(place+'-raw.log'))}
            assert list(baseline)==idx
        lag=[]
        errs=[]
        for x in rows:
            i=x['i']
            assert x['floor'] and x['id']==place and x['t']==3*(i+1)
            j=i if i<cut else max(0,cut*2-i-2)
            orig=ref[j]
            assert match(x['actor'],orig['actor_xyz'])<.0002
            e=match(x['xyz'],orig['eye_xyz'])
            if kind=='film':
                q=baseline[i]
                assert x['t']==q['t'] and q['floor'] and q['id']==place
                assert match(q['actor'],x['actor'])<.0002
                assert match(q['eye'],x['eye'])<.001
                same=match(x['xyz'],q['xyz'])
                assert same<.001,(place,i,same)
                if i>=cut:
                    lag.append(e)
                    e=same
                else:
                    e=max(same,e)
            yaw=abs(math.remainder(x['yaw']-float(orig['yaw_continuous_deg']),360))
            pitch=abs(x['pitch']-float(orig['pitch_input_deg']))
            errs.append((e,yaw,pitch))
        if lag:print(place,'reverse vs rewound forward (m), reported only',max(lag))
        maxima=list(map(max,zip(*errs)))
        print(place,kind,len(rows),'max camera XYZ (m), yaw, pitch (deg)',maxima)
        assert maxima[0]<.001 and max(maxima[1:])<.001
walk=read(result/'streamside-steps.log')
assert len(walk)==13 and all(x['floor'] for x in walk)
print('extra bank steps, max radius from start',max(match(x['actor'],walk[0]['actor']) for x in walk))
