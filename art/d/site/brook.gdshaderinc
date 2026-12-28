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

vec3 stream_paint(vec3 col, vec3 p, vec3 n, float d, float clean, vec4 data, float tooth, float dry){
    float bank=(data.g-.5)*20.+.132*tooth+.113*dry;
    vec3 stone=mix(vec3(.236,.363,.389),vec3(.61,.575,.44),smoothstep(-.19,.25,tooth+.4*dry));
    vec3 earth=mix(col,stone,(.65+.124*tooth)*smoothstep(-.96,-.24,bank));
    if(bank<1.46 && d<29.){
        vec3 chips=gravel(p.xz*vec2(2.94,4.52),tooth,stone,vec3(.917,.899,.719));
        earth=mix(earth,chips,.59*smoothstep(-1.28,-.48,bank)*(1.-smoothstep(14.,29.,d)));
    }
    return mix(earth,earth*vec3(.62,.85,.98),clean*smoothstep(-.55,-.06,bank));
}
