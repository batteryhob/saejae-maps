"""Reel assembly. No colour processing, synthesized frames or image stabilization."""
import subprocess as sp,json,os,math,re,time,sys
from pathlib import Path
FPS=15
S=Path('final')
O=Path('edit')
O.mkdir(exist_ok=True)
preset=json.loads(Path('release/review/times.json').read_text())
route=json.loads(Path('release/review/route.json').read_text())
names=['감돌벼루','도래골','송곳니재','너럭여울','겹굽이벼랑','감투바위재']
day=['밤','밤','새벽','새벽','정오','정오']
place={'a1':'폭포 아래','a11':'눈 내린 솔숲','b1':'달빛 골짜기','b11':'솔숲 안길','c1':'동틀 녘 숲길','c2':'벼랑 위 억새밭','d3':'꽃 그늘','d2':'여울 건너는 길','d1':'폭포로 가는 길','e2':'솔숲 그늘','e1':'절벽 꽃길','f1':'물길 옆 바위틈','f2':'산벚나무 아래','f3':'고갯마루'}
soil={'a1':'earth','a11':'snow','b1':'snow','b11':'earth','c1':'earth','c2':'grass','d3':'earth','d2':'stream','d1':'earth','e2':'grass','e1':'grass','f1':'grass','f2':'grass','f3':'grass'}
liquid={'a1':.90,'d2':.69,'d1':1.,'e1':.14,'f1':.62}
ff=['ffmpeg','-hide_banner','-loglevel','error','-y','-filter_threads','1']
def run(cmd):sp.run(cmd,check=True)
def write(name,obj):Path(name).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
def make():
    seq=[]
    cursor=0
    for row in route:
        key=row[0]
        m=key[0]
        nc=ord(m)-97
        segment=dict(code=key,number=nc+1,region=names[nc],clock=preset[m]['clock'],part=day[nc],title=place[key],start=cursor,duration=row[9],ground=soil[key],water=liquid.get(key,0.))
        if key=='d2':segment['wet']=[3.29,5.33]
        seq.append(segment)
        cursor+=row[9]
    return seq
def chapter(i):
    return i==0 or seq[i]['number']!=seq[i-1]['number']
seq=make()
duration=sum(i['duration'] for i in seq)
def annotate(i):
    row=seq[i]
    n=row['number']
    keep=3.0 if chapter(i) else 1.65
    p=O/(row['code']+'.txt')
    p.write_text('%02d   %s    ·    %s    %s'%(n,row['region'],row['part'],row['clock']))
    alpha=f"min(1,max(0,({keep}+.45-t)/.45))"
    return f"drawtext=fontfile=release/fonts/NanumGothic-Bold.ttf:textfile={p}:fontsize=17:fontcolor=white:x=20:y=20:shadowx=1:shadowy=1:shadowcolor=black@0.68:box=1:boxborderw=8:boxcolor=0x081b26@0.51:alpha='{alpha}'"
def encode(i):
    entry=seq[i]
    k=entry['code']
    count=int(entry['duration']*FPS)
    target=O/(k+'.mp4')
    if target.exists() and target.stat().st_mtime>(S/(k+'.steps')).stat().st_mtime:return
    mov=O/(k+'-tmp.mp4')
    filters=[annotate(i),'scale=out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int','format=yuv420p']
    run(ff+['-threads','1','-framerate',str(FPS),'-start_number','0','-i',str(S/(k+'-%03d.png')),'-vf',','.join(filters),'-frames:v',str(count),'-threads','2','-an','-c:v','libx264','-preset','veryfast','-crf','14','-g','30','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-movflags','+faststart',str(mov)])
    total=int(sp.check_output(['ffprobe','-v','error','-select_streams','v','-of','csv=p=0','-show_entries','stream=nb_frames',str(mov)]))
    assert count==total,(k,count,total)
    mov.replace(target)
    print(k,'encoded',count,flush=True)
def qa(i):
    row=seq[i]
    key=row['code']
    n=int(row['duration']*FPS)
    data=list(map(json.loads,(S/(key+'.jsonl')).read_text().splitlines()))
    assert [r[0] for r in data]==list(range(n)),key
    assert sorted(S.glob(key+'-*.png'))==[S/('%s-%03d.png'%(key,j)) for j in range(n)],key
    assert min(r[-1] for r in data)>100,key
    assert all(r[-2] for r in data),key
    # The native camera opens the field of view while looking up against a slope.
    camera=Path('release/src/player/camera.gd').read_text()
    lo,hi=[float(re.search('const '+n+r' := ([0-9.]+)',camera).group(1)) for n in ('FOV','CRAMPED_FOV')]
    assert all(lo<=r[3]<=hi for r in data),key
    assert max(abs(a[3]-b[3]) for a,b in zip(data,data[1:]))<.55,key
    speed=[math.dist(a[1],b[1])*FPS for a,b in zip(data,data[1:])]
    assert max(speed)<5.2 and min(speed)>.4,(key,min(speed),max(speed))
    nearest=min(math.dist(r[1],r[2]) for r in data)
    assert nearest>1.8
    steps=json.loads((S/(key+'.steps')).read_text())
    assert len(steps)>5 and max(steps)<row['duration']
    log=(S/(key[0]+'.log')).read_text()
    assert 'HOUR '+row['clock'] in log and 'ERROR:' not in log
    summary=json.loads(re.search('^END '+key+' (.*)$',log,re.M).group(1))
    assert summary[0]==n and summary[3]==summary[4]==n*4 and summary[5]<.1
    rot=[abs((a[4]-b[4]+180)%360-180) for a,b in zip(data,data[1:])]
    assert sum(rot)>45 and max(rot)<2.8,(key,sum(rot),max(rot))
    return dict(code=key,frames=n,yaw=round(sum(rot),1),floorTicks=summary[3],fovMax=round(max(r[3] for r in data),4),cameraMin=round(nearest,2),entryMin=round(min(r[-1] for r in data),1),horizontal=summary[2],path=round(sum(speed)/FPS,2),footEvents=len(steps))
def inspect(watch=False):
    while True:
        valid=[]
        for i,row in enumerate(seq):
            key=row['code']
            log=S/(key[0]+'.log')
            if not log.exists() or 'END '+key+' ' not in log.read_text(): continue
            valid.append(qa(i))
            encode(i)
        write('checks.json',valid)
        if not watch or len(valid)==len(seq):break
        time.sleep(18.)
def finish():
    chapters=';FFMETADATA1\ntitle=새재 · 여섯 고개의 숲을 걷다\n'
    for i,r in enumerate(seq):
        r.update(steps=json.loads((S/(r['code']+'.steps')).read_text()))
        if chapter(i):
            end=next((x['start'] for x in seq[i+1:] if x['number']>r['number']),duration)
            chapters+='[CHAPTER]\nTIMEBASE=1/1000\nSTART=%d\nEND=%d\n'%(round(r['start']*1000),round(end*1000))
            chapters+='title=%02d %s · %s %s\n'%(r['number'],r['region'],r['part'],r['clock'])
    write('sequence.json',seq)
    Path('chapters.ffmeta').write_text(chapters)
    Path('list.txt').write_text(''.join('file edit/'+row['code']+'.mp4\n' for row in seq))
    run([sys.executable,str(Path(__file__).resolve().parent/'sound/mix.py'),'sequence.json','mix.wav'])
    run(ff+['-f','concat','-safe','0','-i','list.txt','-i','mix.wav','-f','ffmetadata','-i','chapters.ffmeta','-map','0:v:0','-map','1:a:0','-map_metadata','2','-map_chapters','2','-c:v','copy','-c:a','aac','-b:a','160k','-movflags','+faststart','saejae-woodland.mp4'])
def stream():
    rate=str(int(23800000*8/duration/1000-138))+'k'
    for p in (1,2):
        run(ff+['-threads','2','-i','saejae-woodland.mp4','-map','0:v:0','-map','0:a:0','-map_chapters','0','-threads','3','-c:v','libx264','-b:v',rate,'-preset','medium','-g','40','-pix_fmt','yuv420p','-pass',str(p),'-passlogfile','edit/web']+(['-an','-f','null',os.devnull] if p==1 else ['-c:a','aac','-b:a','128k','-movflags','+faststart','groves.mp4']))
    assert Path('groves.mp4').stat().st_size<25*1024*1024
if __name__=='__main__':
    args=sys.argv[1:]
    if 'once' in args:inspect(False)
    if 'wait' in args:inspect(True)
    if 'finish' in args:
        assert len(json.loads(Path('checks.json').read_text()))==len(seq)
        finish()
    if 'stream' in args:stream()
