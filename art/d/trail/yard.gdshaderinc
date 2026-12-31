
vec3 shelter_ground(vec3 c,vec3 p,float grain,float pull,float fibre,bool frozen){
    vec2 uv=abs(p.xz-vec2(38.,-360.58));
    float tooth=grain*.24+pull*.33+fibre*.15;
    float lip=max(uv.x-2.23,uv.y-2.19)+tooth;
    float under=1.-smoothstep(-.17,.54,lip);
    vec3 stone=mix(vec3(.100,.235,.370),vec3(.240,.405,.560),smoothstep(-.114,.07,tooth));
    return mix(c,stone,under*(1.-smoothstep(141.,144.,p.y)));
}
