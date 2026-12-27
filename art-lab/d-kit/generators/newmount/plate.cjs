/** Build the Korean review plate from panel.sh and verify.sh outputs.
 * Every image in the SVG is embedded directly from the actual Godot frame.
 * Node.js 18+, no third-party packages.
 */
const path = require('node:path');
const [plateDir, reportDir, output] = process.argv.slice(2);
if (!plateDir || !reportDir || !output) {
  console.error('Usage: node plate.cjs <plates> <reports> <out.svg>');
  process.exit(1);
}
const fs = require("node:fs");
const records = JSON.parse(fs.readFileSync(path.join(reportDir, "loaded.json"),"utf8"));
const cards = [
 ["rockfern","바위손·부처손형","조령 군락 기록","바위틈에 붙은 작은 포기에서 여러 갈래로","나뉜 잎끝이 중심을 향해 둥글게 굽는다."],
 ["clubmat","구실사리형","조령 군락 기록","돌 가장자리의 얕은 흙을 따라 옆으로 뻗는다.","가는 줄기 양쪽으로 작은 비늘잎이 겹친다."],
 ["rhodo","꼬리진달래형","현지 형태 기록","한 마디에 두세 갈래 가지가 난다. 초여름에는","가지 끝마다 작은 꽃 19개를 한 송이로 모았다."],
 ["hosta","비비추형","형태 참고","넓은 잎에 접힌 잎맥을 세웠다. 숲 가장자리에서","연보랏빛 통꽃이 잎 위로 고개를 숙인다."],
 ["daylily","원추리형","미술 설정","햇빛이 드는 풀밭에 주황색을 더한다. 길게 휜","잎과 여섯 갈래로 펼친 꽃의 윤곽을 살렸다."]
];
let out = ['<svg width="1600" height="2170" viewBox="0 0 1600 2170" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">','<title>새재 산지의 하층식생</title>','<rect width="1600" height="2170" fill="#f3f2ea"/>','<g font-family="Noto Sans CJK KR, sans-serif">'];
function type(x,y,msg,size=24,color="#293d43",weight=400,anchor="start") {
 out.push(`<text x="${x}" y="${y}" font-size="${size}" font-weight="${weight}" fill="${color}" text-anchor="${anchor}">${msg}</text>`);
}
function rule(y){out.push(`<path d="M75 ${y}H1525" stroke="#bcc8bf" stroke-width="1.5"/>`);}
type(75,66,"SAEJAE    /    D       3D 식생 도판",23,"#427465",600);
type(72,144,"새재 산지의 하층식생",60,"#152e39",700);
type(1525,136,"미술 분류 5개    ·    변주 15개    ·    거리 단계 2개",26,"#344b51",500,"end");
rule(189);
for(let i=0;i<cards.length;i++) {
 const [key,name,basis,line1,line2]=cards[i], top=211+i*353;
 const png=fs.readFileSync(path.join(plateDir, "0", key + ".png")).toString("base64");
 out.push(`<image x="75" y="${top}" width="744" height="310" xlink:href="data:image/png;base64,${png}"/>`);
 type(875,top+42,"0"+(i+1)+"    /    "+key.toUpperCase(),22,"#56786e",600);
 type(1525,top+42,basis,22,i<3?"#267261":"#a05428",600,"end");
 type(873,top+112,name,43,"#142f37",700);
 type(875,top+176,line1,25);
 type(875,top+216,line2,25);
 const rows=[0,1,2].map(n=>records[key+"_0_"+n]);
 const height=rows.map(r=>Math.round(r.top_m*100)), counts=rows.map(r=>r.triangles);
 const range=x=>[Math.min(...x),Math.max(...x)].map(v=>v.toLocaleString("en-US")).join("~");
 type(875,top+281,"지상 높이 "+range(height)+"cm     ·     포기당 삼각형 "+range(counts)+"개",22,"#4f6562",500);
 rule(top+331);
}
type(75,2024,"Godot에서 근경 모델을 정사영으로 촬영했다. 분류별 배율은 다르며 높이는 정지한 모델의 기준값이다.",24,"#354c50",500);
type(75,2071,"조령의 군락 기록은 분류 선택의 근거다. 개체 수와 배치 간격은 게임을 위해 정했다.",24,"#354c50",500);
type(75,2128,"자료    한국학중앙연구원 〈조령〉    ·    산림청 〈조령산〉    ·    대구일보 문경새재 현장 기사    ·    국립수목원 웹진 122호",20,"#526b66");
out.push("</g></svg>");
fs.writeFileSync(output,out.join("\n"));
