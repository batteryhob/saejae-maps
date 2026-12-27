"""Generate D light-style still pools from the measured adverse reaches.
These are world-space animation masks only. Never change the survey, terrain or path."""
from pathlib import Path
import sys
import numpy as np
out=Path(__file__).resolve().parent
# Segment endpoints enclose each positive excursion above the preceding low.
# Radius covers the original painted half-width plus room for bend and brush edges.
pools=[
    ('d_s1', (13.5,12.595), (10.169,15.894), 2.85),
    ('south_link', (6.,20.), (8.509,22.991), 2.65),
    ('south_out', (3.,247.563), (2.,250.3), 1.35),
]
fade=1.5
def weight(p):
    p=np.asarray(p)
    w=np.ones(p.shape[:-1])
    for key,a,b,r in pools:
        v=np.subtract(b,a)
        delta=p-a
        across=delta-np.clip((delta@v)/(v@v),0,1)[...,None]*v
        u=np.clip(((across**2).sum(axis=-1)-r*r)/((r+fade)**2-r*r),0,1)
        w=np.minimum(w,u*u*(3-2*u))
    return w

def patch(src):
    code=src.read_text()
    if 'float d_run_weight(' in code: return code
    def vec(p):
        return f'vec2({p[0]:.3f},{p[1]:.3f})'
    helper="""// D's survey has three small adverse grades. Pool the directional ink there.
// The anti-aliased transition stays fixed in world space. No surface displacement.
float d_pool_edge(vec2 p, vec2 a, vec2 b, float radius){
    vec2 v=b-a;
    vec2 q=p-a;
    vec2 lateral=q-v*clamp(dot(q,v)/dot(v,v),0.,1.);
    float edge=radius+1.50;
    return smoothstep(radius*radius,edge*edge,dot(lateral,lateral));
}
float d_run_weight(vec2 p){
    float w=1.;
"""
    for key,a,b,r in pools:
        helper+=f"    w=min(w,d_pool_edge(p,{vec(a)},{vec(b)},{r:.2f})); // {key}\n"
    helper+='    return w;\n}\n'
    def replace(old,new):
        nonlocal code
        assert code.count(old)==1,old
        code=code.replace(old,new)
    replace('vec3 stream_paint(',helper+'vec3 stream_paint(')
    replace('    vec2 crossflow=vec2(dir.y,-dir.x);','    float run_weight=d_run_weight(p.xz);\n    vec2 drift=dir*run_weight;')
    for s in ['(u-.5)','(v-.5)','(1.-life)']:
        replace('-dir*'+s,'-drift*'+s)
    replace('    float gleam=', '''    // A passing glint can wink in a still pool without sliding uphill.
    float pool_glint=sin(9.8*p.z+1.23*flow+1.55*dry+.44*sin(1.7*t))+sin(3.88*p.x+1.67*flow+.39*sin(1.1*t));
    crest=mix(pool_glint,crest,run_weight);
    float gleam=''')
    replace('float curls=smoothstep','float curls=run_weight*smoothstep')
    return code
if __name__=='__main__':
    rel=Path('art/d/site/brook.gdshaderinc')
    src=Path(sys.argv[1]) if len(sys.argv)>1 else out.parent/'woodland'/rel
    target=out/'patch'/rel
    target.parent.mkdir(exist_ok=True,parents=True)
    target.write_text(patch(src))
