// World-space tapered marks for the protected road shoulders.
// Use derivatives to retire subpixel strokes before they shimmer. No
// extra collision, cameras, screen grain, or foliage in the reserved lane.
vec2 chae_dabs(vec2 plane, float seed, float width){
    vec2 cell=floor(plane);
    vec3 hash3=fract(vec3(cell.xyx)*vec3(.1031,.11369,.13787)+seed);
    hash3+=dot(hash3,hash3.yzx+19.19);
    vec3 ink=fract((hash3.xxy+hash3.yxx)*hash3.zyx);
    vec2 v=fract(plane)-.5-(ink.xy-.5)*vec2(.48,.31);
    float t=v.y*(.86+.6*ink.y);
    float taper=.091-.135*t;
    float nib=abs(v.x-t*(ink.z-.49)*.53+t*t*.19)-taper;
    float contour=max(nib,abs(t)-.254);
    float a=1.-smoothstep(-width,width,contour);
    return vec2(a,ink.z);
}

vec3 chae_verge(vec3 base, vec3 p, float grass, float track, float edge, float wet, float shade, float rime){
    vec2 q=vec2(.82*p.x+.57*p.z,.82*p.z-.57*p.x)+vec2(.21,-.31)*p.y;
    float fw=max(length(dFdx(q)),length(dFdy(q)));
    float fade=(1.-smoothstep(.028,.097,fw))*grass*(1.-wet);
    vec2 field=q+vec2(.12,.27)*sin(q.y*1.52+.71*q.x);
    vec2 a=chae_dabs(field*vec2(4.65,2.38),.41,clamp(fw*1.85,.012,.16));
    vec2 b=chae_dabs(vec2(field.x+.65*field.y,field.y-.23*field.x)*vec2(6.6,3.8),.76,clamp(fw*2.7,.018,.19));
    float patch=smoothstep(-.28,.6,shade+.36*sin(1.7*q.x+.52*q.y)+.20*cos(3.83*q.y-q.x));
    float verge=fade*(1.-track)*smoothstep(-3.92,-2.14,edge);
    vec3 ink=mix(vec3(.026,.255,.268),vec3(.606,.835,.276),step(.58,a.y));
    // Frost leaves ink-blue edges and pale cut straw instead of young
    // shoots. D's original spring pair is the zero-rime endpoint.
    vec3 straw=mix(vec3(.32,.483,.715),vec3(.987,.878,.644),step(.58,a.y));
    ink=mix(ink,straw,rime);
    vec3 body=mix(base,ink,verge*a.x*(.27+.54*patch));
    body=mix(body,ink*vec3(.67,.88,1.04),verge*b.x*(.24+.58*patch));
    vec2 bud=chae_dabs((q.yx+vec2(.31,-.23)*q)*vec2(7.7,6.3),.15,clamp(fw*3.2,.018,.17));
    float drift=smoothstep(.71,.91,bud.y)*(.24+.76*patch);
    vec3 tip=mix(vec3(1.,.51,.59),vec3(1.,.946,.76),step(.85,bud.y));
    tip=mix(tip,vec3(.935,.977,1.),rime);
    return mix(body,tip,bud.x*drift*fade*(1.-smoothstep(.06,1.13,edge)));
}
