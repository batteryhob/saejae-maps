from pathlib import Path
import json,struct,sys,collections
from ctypes import c_float
def f(v):return c_float(v).value
root=Path.cwd()/'runtime'
def read(name):
    trees={}
    others=collections.Counter()
    with open(name,'rb') as src:
        def count():return struct.unpack('<I',src.read(4))[0]
        def txt():return src.read(count()).decode()
        for mesh in range(count()):
            stone=count()
            for s in range(count()):
                shader=txt();n=count();src.seek(12*n,1)
                src.seek(4*count(),1)
                if not stone:src.seek(16*n+(8*n if shader.endswith('/snow/leaves.gdshader') else 0),1)
        src.seek(12,1);w=count();h=count();src.seek(w*h*4,1)
        for t in range(count()):
            key=txt();mesh=count();tag=count();pose=struct.unpack('<12f',src.read(48));data=struct.unpack('<4f',src.read(16))
            if tag:
                others[key,tag,pose,data]+=1
            else:
                assert (key,pose[0],pose[2]) not in trees
                trees[key,pose[0],pose[2]]=pose,data
        assert src.read()==b''
    return trees,others
for m in sys.argv[1:]:
    old,obstacles=read(root.parent/'baseline'/(m+'.bin'))
    live,fixed=read(root/(m+'.bin'))
    aliases={(r[1],r[2]):(r[3],r[4]) for r in json.load(open(root/'roots.json')) if r[0]==m}
    changes={}
    for x,z,*xyz in json.load(open(root.parent/'game/art/shared/groves'/(m+'.json'))):
        k=f(x),f(z)
        changes[aliases.get(k,k)]=tuple(map(f,xyz))
    assert len(old)==len(live)
    bad=[]
    for (model,x,z),(p,data) in old.items():
        dest=changes.get((x,z),p[:3]);sig=model,dest[0],dest[2]
        if sig not in live:
            bad.append(('missing',sig));continue
        pos,meta=live[sig]
        if pos[:3]!=dest:bad.append(('xyz',sig,pos[:3],dest))
        if pos[3:]!=p[3:]:bad.append(('basis',sig,pos[3:],p[3:]))
        if meta[3]!=data[3]:bad.append(('tag',sig,meta[3],data[3]))
    print(m,len(old),'tree poses,',len(changes),'moved roots. All other meshes unchanged:',fixed==obstacles, 'mismatches:',len(bad))
    for b in bad[:4]:print(' ',b)
    assert not bad and obstacles==fixed
