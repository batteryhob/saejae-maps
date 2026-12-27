// Node.js 18+ · 저장소 루트에서 node art-lab/tools/art-check.cjs MAP_SHA [ART_SHA]
// 인계 페이지의 추출 규칙을 사용한다. 커밋의 최종 차이만 검사하며 장면 실행은 별도다.
// Treat a trail converted from a stream as a dry corridor. A stable ID alone
// cannot authorize reusing old wet masks, hand-joined outlets or shore plants.
function readFloors(clean, id) {
  const part=clean.split(/\n\t"floors"\s*:\s*\[/)[1]?.split(/\n\t"\w+"\s*:/)[0];
  if (!part) throw Error(id+' 바닥 목록 형식 점검');
  const rows=part.split(/\n\t\t(?=\{)/).slice(1);
  const fields={};
  for (const row of rows) {
    const key=row.match(/^\{\s*"id"\s*:\s*"([\w-]+)"/)?.[1];
    const kind=row.match(/"kind"\s*:\s*"([\w-]+)"/)?.[1];
    if (!key || !kind || Object.hasOwn(fields,key)) throw Error(id+' 바닥 ID와 용도 확인');
    fields[key]={kind,body:row.replace(/\s/g,'')};
  }
  if (!rows.length || rows.length!==[...part.matchAll(/"kind"\s*:/g)].length)
    throw Error(id+' 바닥 목록 수 확인');
  return fields;
}
function waterDelta(old, next) {
  const union=[...new Set([...Object.keys(old),...Object.keys(next)])];
  return union.filter(key=>old[key]?.kind==='stream' || next[key]?.kind==='stream')
    .filter(key=>old[key]?.body!==next[key]?.body)
    .map(key=>({id:key,from:old[key]?.kind??null,to:next[key]?.kind??null}));
}
function inventory(file, id) {
  const clean = file.split(/\r?\n/).map(x=>x.split('#')[0]).join('\n');
  const get = (s,re) => {
    const m=s.match(re);
    if (!m) throw Error(id+' 형식 확인 필요 '+re);
    return m[1];
  };
  if (get(clean,/"map"\s*:\s*"([^"]+)"/)!==id) throw Error(id+' 맵 ID 오류');
  const bounds=JSON.parse('['+get(clean,/"bounds"\s*:\s*Rect2\(([^)]+)\)/)+']');
  const points=[...clean.matchAll(/\{[^{}]*"see"\s*:[^{}]*\}/g)].map(([s])=>{
    const key=get(s,/"id"\s*:\s*"([^"]+)"/);
    const xyz=JSON.parse('['+get(s,/"pos"\s*:\s*Vector3\(([^)]+)\)/)+']');
    const see=JSON.parse(get(s,/"see"\s*:\s*(\[[^\]]*\])/));
    const hide=JSON.parse(get(s,/"hide"\s*:\s*(\[[^\]]*\])/));
    if (xyz.length!==3||!xyz.every(Number.isFinite)||![see,hide].every(a=>Array.isArray(a)&&a.every(t=>typeof t==='string')&&new Set(a).size===a.length)||see.some(t=>hide.includes(t))) throw Error(key+' 시야 지시 확인');
    return [key,{xyz,see,hide}];
  });
  const views=Object.fromEntries(points);
  if(!points.length||points.length!==Object.keys(views).length||
     points.length!==[...clean.matchAll(/"see"\s*:/g)].length||
     points.length!==[...clean.matchAll(/"hide"\s*:/g)].length||
     bounds.length!==4||!bounds.every(Number.isFinite)) throw Error(id+' 시야 또는 경계 검사 중단');
  // stage-2에서 _build_pieces와 _build_props가 읽는 최상위 행만 수집한다.
  const sections=new Set(['walls','solids','links','props']);
  const slots=['ground','Sky'],pines=[],portals=[];
  const categories=new Set(sections);
  let section='';
  for(const line of clean.split('\n')){
    const name=line.match(/^\t"(\w+)"\s*:\s*\[/);
    if(name){section=name[1];sections.delete(section);continue;}
    if(!categories.has(section)||!/^\t\t\{/.test(line))continue;
    const key=get(line,/^\t\t\{\s*"id"\s*:\s*"([\w-]+)"/);
    if(slots.includes(key)) throw Error(id+' 중복 ID '+key);
    slots.push(key);
    if(/"kind"\s*:\s*"pine"/.test(line))pines.push(key);
    if(/"kind"\s*:\s*"portal"/.test(line))portals.push({key,to:get(line,/"to"\s*:\s*"([a-f])"/)});
  }
  if(sections.size||portals.length!==[...clean.matchAll(/"kind"\s*:\s*"portal"/g)].length)
    throw Error(id+' 조각 목록 형식 점검');
  return {id,title:get(clean,/"title"\s*:\s*"([^"]+)"/),season:'abc'.includes(id)?'늦겨울~초봄':'봄',
    bounds,pines,slots,portals,views,floors:readFloors(clean,id)};
}
function report(read,base,rev,changed) {
  // .gdignore 아래의 보관 자료는 changed에 남기되 맵 재계산 대상에서 뺀다.
  const shared=changed.filter(p=>!(/^(maps\/[a-f](_data\.gd|\.tscn)$|pieces\/[a-f]\/|art\/[a-f]\/|art-lab\/|\.github\/workflows\/art-lab\.yml$|tests\/|\.agents\/|docs\/(?!replacement\.md$))/.test(p)));
  const result={base,rev,shared,changed,maps:[]};
  const artPath=p=>/^(art\/|plants\/|src\/paint\.gdshaderinc$)/.test(p);
  for(const id of 'abcdef'){
    const path='maps/'+id+'_data.gd',scene='maps/'+id+'.tscn';
    if(!read(rev,scene).includes('res://'+path))throw Error(scene+' 연결 확인');
    const old=inventory(read(base,path),id), next=inventory(read(rev,path),id);
    const dirty=changed.some(p=>p===path||p===scene||p.startsWith('pieces/'+id+'/')||p.startsWith('art/'+id+'/'));
    const viewChanges=[...new Set([...Object.keys(old.views),...Object.keys(next.views)])].filter(k=>JSON.stringify(old.views[k])!==JSON.stringify(next.views[k]));
    const targets=Object.values(next.views);
    const {floors,...map}=next;
    const waterChanges=waterDelta(old.floors,floors);
    result.maps.push({...map, waterChanges, counts:[targets.length,...['see','hide'].map(m=>targets.reduce((n,x)=>n+x[m].length,0))],
      viewChanges, rebuild:dirty||shared.length>0||viewChanges.length>0, artChanges:changed.filter(artPath).filter(p=>!/^art\/[a-f]\//.test(p)||p.startsWith('art/'+id+'/'))});
  }
  for(const map of result.maps){
    for(const {key,to} of map.portals){
      if(to===map.id||!result.maps.find(m=>m.id===to)?.portals.some(p=>p.key===key&&p.to===map.id))
        throw Error(map.id+' 출입구 반대쪽 확인 '+key);
    }
  }
  return result;
}
function overlay(entries,maps) {
  const pattern=/^art\/(shared|[a-f])\/[^\\\x00-\x1f]+$/;
  const known=new Set(maps.flatMap(m=>m.slots.map(key=>
    'art/'+(key.includes('_')?key.split('_')[0]:m.id)+'/'+key+'.tscn')));
  const rejected=[],seen=new Set();
  for(const [path,status,mode] of entries){
    const entry=/^art\/[a-f]\/[^/]+\.tscn$/i.test(path);
    if((entry&&!known.has(path))||/\/player\.tscn$/i.test(path)||
       seen.has(path.toLowerCase())||!pattern.test(path)||path.split('/').some(k=>!k||/[. ]$/.test(k))||
       status!=='A'||mode!=='100644') rejected.push(path);
    seen.add(path.toLowerCase());
  }
  if(!entries.length||rejected.length) throw Error('신규 아트 파일만 허용. 겹침 또는 변경 확인 '+JSON.stringify(rejected));
  if(!entries.some(([p])=>known.has(p)))throw Error('연결할 아트 장면이 없음');
  return entries.map(x=>x[0]);
}
const git=(...args)=>require('node:child_process').execFileSync('git',['--no-replace-objects',...args],{encoding:'utf8',maxBuffer:16777216});
const commit=s=>{
  if(!s||!/^[a-f0-9]{40}$/.test(s)) throw Error('확정된 40자리 커밋 SHA 필요');
  if(git('rev-parse','--verify',s+'^{commit}').trim()!==s) throw Error('커밋 SHA 확인 필요');
  return s;
};
const read=(ref,file)=>git('show',ref+':'+file);
function changes(a,b){
  const words=git('diff','--no-ext-diff','--no-textconv','--no-renames','--ignore-submodules=none','--no-color','--raw','-z',a,b,'--').split('\0');
  if(words.pop()!==''||words.length%2)throw Error('변경 목록 읽기 실패');
  const files=[];
  for(let i=0;i<words.length;i+=2){
    const fields=words[i].split(' ');
    if(fields.length!==5||!fields[0].startsWith(':')) throw Error('Git raw 형식 확인');
    files.push([words[i+1],fields[4],fields[1]]);
  }
  return files;
}
if(git('rev-parse','--show-prefix').trim()) throw Error('저장소 루트에서 실행하세요');
const base=commit('c999ca317247564ad048f87db1ae87e5c8aed750');
if(process.argv.length<3||process.argv.length>4)throw Error('node art-check.cjs MAP_SHA [ART_SHA]');
const rev=commit(process.argv[2]);
const result=report(read,base,rev,changes(base,rev).map(e=>e[0]));
if(process.argv.length===4){
  const art=commit(process.argv[3]);
  const files=changes(rev,art);
  result.art=art;
  result.added=overlay(files,result.maps);
}
result.crossings=result.maps.flatMap(m=>m.portals.filter(p=>m.id<p.to).map(p=>({
  key:p.key,from:m.id,to:p.to,
  recheck:[m.id,p.to].some(id=>result.maps.find(x=>x.id===id).rebuild||
    result.added?.some(path=>path.startsWith('art/'+id+'/')||path.startsWith('art/shared/')))
})));
console.log(JSON.stringify(result,null,2));
