#include "app.hpp"
#include <cassert>
#include <unordered_map>
// The narrow-phase tests and terrain clipping are shared with the placement fitter.
// Index immutable obstacle faces once for the map. Sort AABB centres, split longest axis.
struct Block { Box box; int left=0,right=0,start=0,end=0; };
struct World {
 const Scene &scene;
 const Terrain &land;
 vector<Block> nodes;
 vector<Obstacle> faces;
 World(Scene &s,const Terrain &g) :scene(s),land(g){
  for(size_t i=0;i<scene.stones.size();++i){
   const auto &r=scene.stones[i];
   for(const auto&m:scene.meshes[r.mesh]){
    auto p=[&](size_t k){return r.pos+r.basis*m.verts[m.indices[k]];};
    for(size_t j=0;j<m.indices.size();j+=3){
     Tri t{p(j),p(j+1),p(j+2)};
     faces.push_back({t,t.box(),int(i)});
    }
   }
  }
  nodes.reserve(faces.size()/3);
  build(0,faces.size());
 }
 int build(int begin,int end){
  int id=nodes.size();
  nodes.emplace_back();
  Box box;
  for(int k=begin;k<end;++k){
   box.add(faces[k].box.lo);
   box.add(faces[k].box.hi);
  }
  nodes[id].box=box;
  if(end-begin<=12){nodes[id].start=begin;nodes[id].end=end;return id;}
  V ext=box.hi-box.lo;
  int axis=ext.x>=ext.z && ext.x>=ext.y?0:(ext.z>=ext.y?2:1);
  int mid=begin+(end-begin)/2;
  auto centre=[&](const Box &b){ const V v=b.lo+b.hi; return axis==0?v.x:axis==1?v.y:v.z;};
  std::nth_element(faces.begin()+begin,faces.begin()+mid,faces.begin()+end,
    [&](const Obstacle &a,const Obstacle &b){return centre(a.box)<centre(b.box);});
  int left=build(begin,mid); int right=build(mid,end);
  nodes[id].left=left; nodes[id].right=right;
  return id;
 }
 bool any(const Box& box,int ix=0) const {
  auto &n=nodes[ix]; if(!n.box.meets(box))return false;
  if(n.left)return any(box,n.left)||any(box,n.right);
  for(int i=n.start;i<n.end;++i)if(box.meets(faces[i].box))return true;
  return false;
 }
 bool collides(const Tri &tri, const Box& box,float foot,float wind,int ix=0)const{
  auto &n=nodes[ix];if(!n.box.meets(box))return false;
  if(n.left)return collides(tri,box,foot,wind,n.left)||collides(tri,box,foot,wind,n.right);
  for(int i=n.start;i<n.end;++i) {
   auto &o=faces[i];
   if(!box.meets(o.box))continue;
   if(wind>0){
    if(swept(tri,o.face,wind))return true;
    continue;
   }
   const auto &rock=scene.stones[o.stone];
   auto visible=[&](V p){
    if(rock.key=="horizon")return p.y>=foot+collar;
    if(rock.key=="wall" && std::abs(p.y-foot)<.16f) {
       auto f=o.face;
       V n=(f.b-f.a).cross(f.c-f.a);
       if(n.y*n.y>.5f*n.dot(n))return false;
    }
    return p.y>land.height(p)+.0001f;
   };
   if(edges(tri,o.face,visible)||edges(o.face,tri,visible))return true;
  }
  return false;
 }
 float peak(const Box &b)const{
  float h=-1.e6f;
  int x0=max(0,land.col(b.lo.x)), x1=min(land.nx-2,land.col(b.hi.x));
  int z0=max(0,land.row(b.lo.z)), z1=min(land.nz-2,land.row(b.hi.z));
  for(int z=z0;z<=z1;z++)for(int x=x0;x<=x1;x++)h=max(h,land.peak(x,z));
  return h+clearance;
 }
};
struct Root {
 Stand instances;
 vector<Patch> parts;
 vector<Box> boxes;
 const vector<V> *ends=nullptr;
 bool move=false;
 Root(const Stand& models):instances(models){
  const auto &r=instances.at(0);
  move=instances.size()==3&&!r.fixed()&&!r.ledge();
  if(!move)return;
  auto pos=r.key.find('_');
  auto name=r.key.substr(0,pos)+"_"+r.key.substr(r.key.rfind('_')+1);
  auto it=root_ends.find(name);
  if(it!=root_ends.end())ends=&it->second;
 }
 // Recompute adaptive root tips at the destination, as in root_fit.gd.
 Color fitted(const Terrain& land,V p)const{
  const auto &r=instances[0];
  if(!ends)return r.data;
  float reach=1,gap=0;
  for(float factor:{1.f,.9f,.8f,.7f,.6f,.5f,.4f,.3f,.2f,.1f,.05f,0.f}){
    gap=-1.e8f; reach=factor;
    for(V tip:*ends){
     V v=r.basis*tip;
     gap=max(gap,p.y+v.y-land.height(p+v*reach));
    }
    if(gap<=.38f)break;
  }
  return {1.f-reach,max(0.f,gap+.04f)/std::sqrt(r.basis.y.dot(r.basis.y)),1.f,r.data.a};
 }
 void update(const World &w,V p) {
  Color c=fitted(w.land,p);
  auto &prev=instances[0].data;
  if(!parts.empty()&&c.r==prev.r&&c.g==prev.g)return;
  if(ends) for(auto&r:instances)if(r.data.b>.5f){r.data.r=c.r;r.data.g=c.g;}
  parts=w.scene.shape(instances);
  boxes.resize(parts.size());
  for(int i=0;i<parts.size();i++){
    Box b;
    for(auto pt:parts[i].points)b.add(pt);
    V pad{parts[i].wind,0,parts[i].wind};
    boxes[i]={b.lo-pad,b.hi+pad};
  }
 }
 bool pass(const World &w,V p,float foot,bool strict){
  auto &g=w.land;
  update(w,p);
  for(size_t k=0;k<parts.size();++k) {
   auto &part=parts[k];
   float wind=part.wind, base=wind>0?-1e6f:foot+collar;
   // Extra epsilon only on the broad phase covers the two addition orders.
   V eps{.0002f,.0002f,.0002f};
   Box box{boxes[k].lo+p-eps,boxes[k].hi+p+eps};
   float highest=w.peak(box);
   bool terrain=highest>=max(base,box.lo.y)&&box.hi.y>=base;
   bool stones=w.any(box);
   if(!terrain&&!stones)continue;
   if(terrain && strict)for(auto v:part.points){
    v=v+p;
    if(v.y>=base&&v.y<=highest&&v.y<=g.height(v)+clearance&&
       g.col(v.x)>=0&&g.row(v.z)>=0&&g.col(v.x)<g.nx-1&&g.row(v.z)<g.nz-1)return false;
   }
   auto &ix=*part.indices;
   for(size_t j=0;j<ix.size();j+=3) {
    Tri tri{p+part.points[ix[j]],p+part.points[ix[j+1]],p+part.points[ix[j+2]]};
    Box b=tri.box(wind);
    if(terrain&&highest>=max(base,b.lo.y)&&b.hi.y>=base&&g.hits(tri,b,base,wind))return false;
    if(stones&&w.collides(tri,b,foot,wind))return false;
   }
  }
  return true;
 }
};
struct Row {long long id;float x,z;size_t seq;};
struct Answer {long long id;float y;bool yes;};
int main(int argc,char **argv)try{
 if(argc<2||string(argv[1]).size()!=1||argv[1][0]<'a'||argv[1][0]>'f')throw std::runtime_error("check a..f [--list|--first|--verify]");
 char map=argv[1][0];DB db(map);auto &land=db.g;
 bool first=false,reference=false,strict=true;
 for(int k=2;k<argc;k++){
  string flag(argv[k]);
  if(flag=="--list"){db.list(map);return 0;}
  if(flag=="--first")first=true;
  else if(flag=="--verify")reference=true;
  else if(flag=="--standard")strict=false;
  else throw std::runtime_error("Unknown flag "+flag);
 }
 std::map<Coord,vector<Row>> tasks;
 vector<Answer> result;
 string line;
 while(std::getline(std::cin,line)){
  if(line.empty()||line[0]=='#')continue;
  std::replace(line.begin(),line.end(),',',' ');
  std::istringstream input(line);
  long long id;float x,z,dx,dz;
  if(!(input>>id>>x>>z>>dx>>dz))throw std::runtime_error("Bad input: "+line);
  tasks[{x,z}].push_back({id,dx,dz,result.size()});
  result.push_back({id,0,false});
 }
 const auto start=std::chrono::steady_clock::now();
 World world(db.scene,land);
 if(reference){db.scene.bins.clear();db.scene.index_stones();}
 int found=0,passed=0,tested=0,unknown=0;
 for(auto &[key,candidates]:tasks){
  auto it=db.scene.trees.find(key);
  if(it==db.scene.trees.end()){unknown++;continue;}
  Root root(it->second);
  if(!root.move)continue;
  auto origin=it->second.front().pos;
  float orig_h=land.height(origin);
  ++found;
  for(Row row:candidates){
   V p{row.x,0,row.z};
   if(land.col(p.x)<0||land.row(p.z)<0||land.col(p.x)>=land.nx-1||land.row(p.z)>=land.nz-1)continue;
   float h=land.height(p);
   p.y=origin.y+(h-orig_h);
   ++tested;
   bool ok=root.pass(world,p,h,strict);
   if(reference){
    auto copy=root.instances;
    for(auto&r:copy)r.pos=p;
    Probe test(db.scene,land,copy);
    bool other=!test.inspect(identity,true)&&!test.inspect(identity,false);
    if(ok!=other){std::cerr<<"Mismatch id "<<row.id<<" fast "<<ok<<" ref "<<other<<"\n";return 3;}
   }
   if(!ok)continue;
   ++passed;result[row.seq].yes=true;result[row.seq].y=p.y;
   if(first)break;
  }
 }
 std::cout<<std::setprecision(10);
 for(auto &a:result)if(a.yes)std::cout<<a.id<<" "<<a.y<<"\n";
 double elapsed=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
 std::cerr<<map<<" "<<found<<" trees, "<<unknown<<" unknown, "<<passed<<"/"<<tested<<" passed in "<<elapsed<<" s\n";
 return unknown?4:0;
}catch(std::exception &e){std::cerr<<e.what()<<"\n";return 2;}
