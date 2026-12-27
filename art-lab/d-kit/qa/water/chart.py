from pathlib import Path
import csv, json,base64
d=Path(__file__).parent
rows=list(csv.DictReader((d/'sections.csv').open()))
cross=list(csv.DictReader((d/'cross.csv').open()))
sections=[]
for i in [0,132,264,142,3]:
    record=rows[i]
    points=[[float(r['lateral_m']),float(r['ground_y']),int(r['wet']),int(r['dry'])] for r in cross if int(r['station'])==i]
    sections.append([record,points])
pics=[['data:image/png;base64,'+base64.b64encode((d/(s+str(i)+'.png')).read_bytes()).decode() for i in range(4)] for s in ['before','after']]
page='''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>너럭여울 D · 물길 검수</title>
<style>body{background:#f7f5ea;color:#172f33;max-width:1180px;margin:3vw auto;padding:1em;font:16px/1.6 sans-serif}
h1,h2{letter-spacing:-.04em;margin-bottom:.3em}h2{border-top:1px solid #afbcba;padding-top:1em}div{display:flex;gap:12px}figure{margin:0;flex:1}
img,svg{width:100%;display:block}button{font:inherit;border:1px solid #b1c2bc;background:transparent;color:inherit;padding:.35em .6em;border-radius:4px;margin:.3em .2em .3em 0;cursor:pointer}button.active{background:#164f54;color:white}figcaption{font-weight:bold}svg{background:white;margin-top:1em}
@media(max-width:640px){div{display:block}body{font-size:14px}}</style>
<h1>너럭여울 D · 물길 검수</h1>
<p>여름, d_s1의 얕은 소. 같은 시점의 Godot 화면을 나란히 배치했다. 네 시점을 넘기며 물결의 방향과 둑을 비교할 수 있다.</p>
<div><figure><figcaption>기존</figcaption><img id="a"></figure><figure><figcaption>수정</figcaption><img id="b"></figure></div>
<nav id="frames"></nav>
<p>중앙 물색의 프레임 간 평균 RGB 변화량은 17.62에서 0.75로 줄었다. 왼쪽 강둑은 전후 3.40으로 같았다. 물결이 경사를 거슬러 이동하는 세 곳에 잔잔한 반짝임을 남겼다. 실제 수심과 지형은 바꾸지 않았다.</p>
<h2>서쪽 지류 단면</h2><nav id="sections"></nav>
<svg viewBox="0 0 960 260" id="chart"></svg>
<p id="info"></p><p>가로축은 d_f1 중심에서 물쪽을 양수로 본 거리다. 세로축은 지면 고도이며 높이 차이를 읽도록 단면마다 세로 배율을 바꿨다. 청록선은 물색 아래의 땅, 황토선은 마른 보행면이다. 마른 폭은 길 설계선 안에서 경사가 40도 이하이고 물색을 벗어나는 폭이다.</p>
<p>265개 중 107개 단면에서 물색 중심 지표가 흙길 중심보다 더 높다. 물리 수면 계획이 생기면 하상과 둑을 다시 확인해야 한다. 합류점 중심 (8, 142)은 여울 안에 있다.</p>
<script>
const pics=PICS, data=DATA, el=id=>document.getElementById(id)
function select(id,names,draw){let bar=el(id);names.forEach((s,i)=>{let b=document.createElement('button');b.textContent=s;b.onclick=()=>{for(const t of bar.children)t.classList.remove('active');b.classList.add('active');draw(i)};bar.appendChild(b)});bar.children[0].click()}
select('frames',['시점 1','시점 2','시점 3','시점 4'],i=>{el('a').src=pics[0][i];el('b').src=pics[1][i]})
select('sections',['입구 0','굽이 132','합류 직전 264','최협부 142','높이 차 최대 3'],i=>{
let [r,p]=data[i];p=p.filter(t=>Math.abs(t[0])<=3.9)
let ys=p.map(t=>t[1]),min=Math.min(...ys),max=Math.max(...ys),X=x=>515+x*105,Y=y=>212-172*(y-min)/(max-min)
let html=''
for(let j=0;j<=4;j++){let h=min+j*(max-min)/4;html+='<path d="M92 '+Y(h)+'H936" stroke="#deded7"/><text x="10" y="'+(Y(h)+5)+'">'+h.toFixed(2)+' m</text>'}
for(let j=-3;j<=3;j++)html+='<text x="'+X(j)+'" y="245" text-anchor="middle">'+j+' m</text>'
for(let k=1;k<p.length;k++){let [x,y,w,d]=p[k],q=p[k-1];html+='<path stroke-linecap="round" stroke-width="5" stroke="'+(w?'#048f9a':d?'#bd7022':'#69736d')+'" d="M'+X(q[0])+' '+Y(q[1])+'L'+X(x)+' '+Y(y)+'"/>'}
el('chart').innerHTML=html;el('info').textContent='물색 중심 지면 '+(+r.wet_ground_y).toFixed(3)+'m · 흙길 중심 지면 '+(+r.trail_ground_y).toFixed(3)+'m · 마른 폭 '+(+r.dry_width_m).toFixed(2)+'m · 기본 흙길 폭 '+(+r.base_track_width_m).toFixed(2)+'m'
})
</script></html>'''
(d/'water.html').write_text(page.replace('PICS',json.dumps(pics)).replace('DATA',json.dumps(sections)))
