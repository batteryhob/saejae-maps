"""Audit the fixed step and encode directly from Godot frames. No retiming."""
from pathlib import Path
import collections,json,subprocess,sys,hashlib,math,csv
def probe(fn):
 r=subprocess.run(['ffprobe','-v','error','-select_streams','v','-show_entries','stream=nb_frames,duration,width,height,r_frame_rate,codec_name','-of','json',str(fn)],check=True,capture_output=True)
 return json.loads(r.stdout)['streams'][0]
def vec(r,k):return [float(s) for s in r[k][1:-1].split(',')]
def dist(r,t,k):return math.dist(vec(r,k),vec(t,k))
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def save(out,fn,rows):
 with open(out/fn,'w',encoding='utf-8-sig',newline='') as h:
  w=csv.DictWriter(h,list(rows[0]));w.writeheader();w.writerows(rows)
if __name__=='__main__':
 src=Path(sys.argv[1]).resolve();out=Path(sys.argv[2]).resolve();out.mkdir(parents=True,exist_ok=True)
 season=sys.argv[3]
 cuts=sys.argv[4:]
 txt=src.with_suffix('.log').read_text()
 assert 'ERROR:' not in txt and 'D STYLE light / '+season in txt
 tracks=collections.defaultdict(list)
 for l in txt.splitlines():
  if l.startswith('FRAME '):
   r=json.loads(l[6:]);tracks[r['cut']].append(r)
 if not cuts:cuts=list(tracks)
 base=out/season;store=out/'intermediate';store.mkdir(exist_ok=True)
 stats=[];all_frames=[];lines=[]
 for cut in cuts:
  rows=tracks[cut]; n=len(rows)
  assert len(list(src.glob(cut+'-*.png')))==n and n>0
  stride=rows[0]['tick'];fps=60//stride
  assert n*stride==300 and stride*fps==60
  for i,r in enumerate(rows):
   assert r['floor'] and r['frame']==i and r['tick']==(i+1)*stride and abs(r['dt']-1./fps)<.00001
   f=src/(cut+'-%04d.png'%i)
   assert f.is_file() and f.stat().st_size>10000
   all_frames.append({**r,'png_sha256':sha(f)})
  pair=list(zip(rows[1:],rows))
  motion=sum(dist(a,b,'cam') for a,b in pair)
  assert motion>.2
  fn=store/(season+'-'+cut+'.mp4')
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-threads','2','-framerate',str(fps),'-i',str(src/(cut+'-%04d.png')),'-frames:v',str(n),'-an','-vf','scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:v','libx264','-preset','veryfast','-threads','2','-g',str(fps*2),'-crf','17','-maxrate','8500k','-bufsize','9500k','-movflags','+faststart',str(fn)],check=True)
  result=probe(fn)
  assert int(result['nb_frames'])==n and abs(float(result['duration'])-n/fps)<.002
  lines.append("file 'intermediate/"+fn.name+"'")
  stats.append(dict(season=season,shot=cut,tick_stride=stride,frames=n,fps=fps,duration_s=n/fps,grounded=sum(r['floor'] for r in rows),walk_m=round(sum(dist(a,b,'player') for a,b in pair),3),cam_m=round(motion,3),max_cam_step_m=round(max(dist(a,b,'cam') for a,b in pair),3),first_player=rows[0]['player'],last_player=rows[-1]['player']))
  print(stats[-1],flush=True)
 listing=base.with_suffix('.txt');listing.write_text('\n'.join(lines)+'\n')
 video=base.with_suffix('.mp4')
 subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','concat','-safe','1','-i',str(listing),'-map','0:v:0','-c','copy','-movflags','+faststart',str(video)],check=True)
 r=probe(video); print(season,r,video.stat().st_size,sha(video),flush=True)
 assert int(r['nb_frames'])==len(all_frames)
 assert abs(float(r['duration'])-sum(s['duration_s'] for s in stats))<.003
 assert video.stat().st_size<24000000
 save(out,season+'-paths.csv',stats)
 save(out,season+'-log.csv',all_frames)
