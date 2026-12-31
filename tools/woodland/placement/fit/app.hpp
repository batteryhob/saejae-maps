#include "scene.hpp"
#include "tables.hpp"
#include <sstream>
#include <chrono>
#include <cmath>

struct DB{
 Input input;
 Scene scene;
 Terrain g;
 static Input& assets(Input& f,Scene& scene){scene.read_assets(f);return f;}
 DB(char map):input((string("baseline/")+map+".bin").c_str()),g(assets(input,scene)){scene.read_instances(input);}
 void list(char m){
  std::cout << std::setprecision(10);
  std::cout << "key,orig_x,orig_y,orig_z,src_x,src_z,width,height,tag,young,locked,ledge,lods,basex_x,basex_y,basex_z,basey_x,basey_y,basey_z,basez_x,basez_y,basez_z,ground_y,keys\n";
  for(const auto &[point,stand]:scene.trees){
   const auto &r=stand[0];
   const auto &aliases=ledger.at(m);
   Coord src=aliases.count(point)?aliases.at(point):point;
   auto b=r.basis;
   std::cout<<r.key<<','<<r.pos.x<<','<<r.pos.y<<','<<r.pos.z<<','<<src.first<<','<<src.second<<','<<std::hypot(b.x.x,b.x.z)<<','<<b.y.y<<','<<r.data.a<<','<<recruits.at(m).count(point)<<','<<r.fixed()<<','<<r.ledge()<<','<<stand.size();
   for(auto v:{b.x,b.y,b.z})std::cout<<','<<v.x<<','<<v.y<<','<<v.z;
   std::cout<<','<<g.height(r.pos)<<',';
   for(int i=0;i<stand.size();++i)std::cout<<(i?"|":"")<<stand[i].key;
   std::cout<<'\n';
  }
 }
};
