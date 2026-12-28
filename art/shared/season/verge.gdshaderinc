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
    body=mix(body,tip,bud.x*drift*fade*(1.-smoothstep(.06,1.13,edge)));
    // Broader reed strokes, grouped by the same world-space wash that shades
    // adjacent banks. They remain legible across a ford after fine tips retire.
    float clump=smoothstep(-.36,.71,shade+.48*sin(.77*q.x+1.6*q.y)+.14*cos(3.43*q.x-1.6*q.y));
    float clump_gate=(1.-track)*(1.-wet)*grass*(1.-.72*rime)*smoothstep(-3.82,-2.61,edge);
    float broad=clump_gate*(1.-smoothstep(.095,.33,fw));
    vec2 l=field+vec2(.17,.13)*sin(1.38*q.x+.91*q.y);
    vec2 fan=chae_dabs(vec2(l.x+.4*l.y,l.y-.29*l.x)*vec2(2.24,1.03),.36,clamp(fw*.94,.018,.23));
    vec2 reed=chae_dabs(vec2(l.x-.39*l.y,l.y+.08*l.x)*vec2(3.31,1.65),.74,clamp(fw*1.27,.018,.23));
    vec3 sage=mix(vec3(.067,.321,.25),vec3(.692,.876,.318),clump);
    vec3 daub=mix(vec3(.049,.30,.252),sage,step(.41,fan.y));
    body=mix(body,sage,broad*.19);
    body=mix(body,daub,broad*(.35+.47*clump)*fan.x);
    vec3 flower=mix(vec3(1.,.34,.51),vec3(1.,.945,.58),step(.5,clump));
    return mix(body,mix(sage,flower,smoothstep(.69,.93,reed.y)),broad*reed.x*(.17+.77*patch)*clump);

}
