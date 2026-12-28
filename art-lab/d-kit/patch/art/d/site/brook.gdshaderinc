// D. One river shared by the bank, stone and painterly glints. Flow follows
// the centreline. The fall and the crest are separate meshes.
uniform sampler2D site : filter_linear,repeat_disable;
uniform sampler2D wash_field : filter_linear,repeat_disable;
uniform bool freeze=false;
uniform vec3 traveller;
uniform float running=0.;
uniform vec4 footprints[4];
float streak_water(vec2 q){
    return clamp((texture(paper,q).r-.57)*4.1,-1.,1.);
}
// Broken, broad stones. The short line at a stone's high edge follows the light.
vec3 gravel(vec2 uv, float tooth, vec3 base, vec3 chalk){
    vec2 cell=floor(uv);
    vec2 local=fract(uv);
    vec2 reach=vec2(0.);
    float best=10.;
    float pick=0.;
    for(int u=-1;u<=1;++u){
        for(int v=-1;v<=1;++v){
            vec2 id=vec2(float(u),float(v));
            vec2 grain=fract((cell+id)*vec2(.1031,.1030));
            grain+=dot(grain,grain.yx+33.33);
            vec2 rnd=fract((grain.yx+grain.xx)*grain.xy);
            vec2 off=(local-id-(.17+.66*rnd));
            float cost=dot(off,off);
            if(cost<best){best=cost;reach=off;pick=rnd.x;}
        }
    }
    float mask=max(0.,smoothstep(.15,.43,pick));
    float lobe=max(length(reach)*.79,max(abs(reach.x),abs(reach.y))*.93);
    float edge=lobe+.019*tooth-.071*pick;
    float block=1.-smoothstep(.21,.25,edge);
    float light=dot(reach,vec2(-.33,.68))+.056*tooth+.08*pick;
    vec3 fill=mix(base*.75,base*1.12+.05,smoothstep(-.07,-.024,light));
    fill=mix(fill,chalk,smoothstep(.094,.14,light)*(.35+pick*.45));
    return mix(base*.91,fill,block*mask);
}
// D's survey has three small adverse grades. Pool the directional ink there.
// The anti-aliased transition stays fixed in world space. No surface displacement.
float d_pool_edge(vec2 p, vec2 a, vec2 b, float radius){
    vec2 v=b-a;
    vec2 q=p-a;
    vec2 lateral=q-v*clamp(dot(q,v)/dot(v,v),0.,1.);
    float edge=radius+1.50;
    return smoothstep(radius*radius,edge*edge,dot(lateral,lateral));
}
float d_run_weight(vec2 p){
    float w=1.;
    w=min(w,d_pool_edge(p,vec2(13.500,12.595),vec2(10.169,15.894),2.85)); // d_s1
    w=min(w,d_pool_edge(p,vec2(6.000,20.000),vec2(8.509,22.991),2.65)); // south_link
    w=min(w,d_pool_edge(p,vec2(3.000,247.563),vec2(2.000,250.300),1.35)); // south_out
    return w;
}
vec3 stream_paint(vec3 col, vec3 p, vec3 n, float d, float clean, vec4 data, float tooth, float dry){
    float signed_edge=(data.g-.5)*20.;
    float bank=signed_edge+.132*tooth+.113*dry;
    vec4 cover=texture(wash_field,(p.xz-path_bounds.xy)/path_bounds.zw);
    vec3 stone=mix(vec3(.236,.363,.389),vec3(.61,.575,.44),smoothstep(-.19,.25,tooth+.4*dry));
    if(freeze)stone=mix(stone,vec3(.76,.876,.97),.69);
    vec3 earth=mix(col,stone,(.65+.124*tooth)*smoothstep(-.96,-.24,bank));
    vec2 dir=normalize((cover.rg-.5)+vec2(.0002));
    float run_weight=d_run_weight(p.xz);
    vec2 drift=dir*run_weight;
    float t=TIME*(freeze?.031:1.04);
    float u=fract(t*.24),v=fract(t*.24+.5);
    float blend=abs(2.*u-1.);
    vec2 pu=p.xz-drift*(u-.5)*2.9;
    vec2 pv=p.xz-drift*(v-.5)*2.9;
    float flow=mix(streak_water(pu*vec2(.094,.32)),streak_water(pv*vec2(.094,.32)),blend);
    if(bank<1.46 && d<29.){
        vec2 rv=(p.xz+vec2(.05*flow,.03*dry)*step(.0,bank))*vec2(2.94,4.52);
        vec3 stones=gravel(rv,tooth,stone,vec3(.917,.899,.719));
        earth=mix(earth,stones,.59*smoothstep(-1.28,-.48,bank)*(1.-smoothstep(14.,29.,d)));
    }
    if(bank<-.24 || clean<.01)return earth;
    float wind=mix(streak_water(pu*vec2(.416,.142)),streak_water(pv*vec2(.416,.142)),blend);
    float pressure=.53*flow+.25*wind+.234*tooth+.16*dry;
    float deep=smoothstep(.32,2.4,bank+.52*pressure);
    float shallow=1.-smoothstep(.02,1.30,bank+.06*tooth);
    float shade=clamp(cover.a+.68*cover.b,0.,1.);
    vec3 water=mix(vec3(.138,.745,.677),vec3(.045,.393,.515),deep);
    water=mix(water,vec3(.133,.664,.675),.68*smoothstep(.13,.21,pressure+.18*deep));
    // Broad cel shadows, lighter runs of jade and broken underpainting.
    water=mix(water,vec3(.047,.326,.399),.81*smoothstep(.53,.69,shade-.19*pressure));
    water+=vec3(.065,.098,.094)*pressure;
    float silt=.65*shallow+.15*(1.-deep);
    water=mix(water,earth,clamp(silt,.0,1.));
    float sky=smoothstep(5.,29.,d)*.52+min(.25,abs(n.x)*.5);
    water=mix(water,vec3(.373,.794,.935),sky*.71);
    if(freeze)water=mix(water,vec3(.58,.808,.954),.38+.48*smoothstep(.45,1.26,1.58-bank+.25*tooth));
    float foam=(1.-smoothstep(.022,.089,abs(bank-.14-.073*wind-.108*flow)))*smoothstep(-.34,.12,pressure+.24);
    float surge=smoothstep(.14,.29,length(n.xz))*smoothstep(.29,.55,pressure);
    float crest=sin(9.8*p.z+1.23*flow+1.55*dry+1.61*sin(p.x*1.25+flow)-t*2.7)+sin(3.88*p.x+1.67*flow+3.1*sin(.91*p.z+1.3*pressure)+t*.84);
    // A passing glint can wink in a still pool without sliding uphill.
    float pool_glint=sin(9.8*p.z+1.23*flow+1.55*dry+.44*sin(1.7*t))+sin(3.88*p.x+1.67*flow+.39*sin(1.1*t));
    crest=mix(pool_glint,crest,run_weight);
    float gleam=smoothstep(1.58,1.81,crest+.4*flow-.2+.22*dry);
    float curls=run_weight*smoothstep(.37,.51,pressure)*smoothstep(.62,.95,cos(p.z*16.+flow*2.8+dry+1.19*p.x-3.*t));
    float stone_edge=smoothstep(.17,.27,shade)*(1.-smoothstep(.34,.48,shade))*smoothstep(.035,.197,pressure);
    float glint=max(max(foam*.79,stone_edge),max(gleam*.9,max(.81*curls,surge)));
    vec2 offset=(p.xz-traveller.xz);
    if(dot(offset,offset)<4. && abs(p.y-traveller.y)<.56){
        float radius=length(offset+dir*.043);
        float wave=fract(TIME*.695-.34);
        float outer=.225+.78*wave;
        float inner=abs(radius-.255-.032*flow-.027*wind);
        float ring=abs(radius-outer+.058*wind+.017*tooth);
        float hit=1.-smoothstep(.015,.038,inner);
        float arc=(1.-smoothstep(.006,.026,ring))*(1.-wave)*smoothstep(-.3,.12,tooth+flow+.08*dry);
        glint=max(glint,max(arc,hit*(.71+.28*tooth))*(freeze?.0:1.));
        water=mix(water,vec3(.054,.282,.312),.34*(1.-smoothstep(.19,.42,radius)));
    }
    if(!freeze && dot(offset,offset)<36. && d<15.){
        for(int i=0;i<4;i++){
            vec4 shoe=footprints[i];
            float life=shoe.w;
            if(life<=.0||abs(shoe.y-p.y)>.56)continue;
            vec2 delta=p.xz-shoe.xz-drift*(1.-life)*.19;
            float radius=length(delta);
            float band=radius-(.125+.493*(1.-life))+.042*wind+.011*tooth;
            float ruff=1.-smoothstep(.009,.058,abs(band));
            float flash=smoothstep(.72,.93,life)*(1.-smoothstep(.06,.232,radius));
            float broken=smoothstep(-.21,.17,tooth+.37*flow+.39*life);
            glint=max(glint,(.87*ruff*broken+.51*flash)*life);
            water=mix(water,vec3(.046,.278,.383),.42*life*(1.-smoothstep(.06,.19,abs(band+.048))));
        }
    }
    water=mix(water,vec3(.915,1.,.981),clamp(glint,0.,1.));
    return mix(earth,water,smoothstep(-.11,.04,bank)*clean);
}
