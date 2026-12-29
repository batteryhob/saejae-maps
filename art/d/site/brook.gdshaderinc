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

vec2 pebble_pick(vec2 at){
    vec3 a=fract(vec3(at.xyx)*vec3(.1031,.1030,.0973));
    a+=dot(a,a.yzx+33.33);
    return fract((a.xx+a.yz)*a.zy);
}
// Round stones the current has sorted. They lie in families with silt between.
// x: ink under the belly, y: how much of the back is bare paper, z: the stone.
vec3 pebbles(vec2 at, float crowd, float rag){
    vec2 cell=floor(at);
    vec2 local=fract(at);
    float foot=0.;
    float body=0.;
    float belly=0.;
    float back=0.;
    for(int u=-1;u<=1;++u){
        for(int v=-1;v<=1;++v){
            vec2 id=vec2(float(u),float(v));
            vec2 spot=pebble_pick(cell+id+vec2(3.7,11.9));
            vec2 kind=pebble_pick(cell+id+vec2(41.3,7.1));
            if(kind.x<crowd){
                float size=mix(.17,.42,kind.y*kind.y);
                float turn=6.283*spot.x;
                vec2 off=(local-id-.5-.46*(spot-.5))/size;
                vec2 lean=vec2(off.x*cos(turn)+off.y*sin(turn),(off.y*cos(turn)-off.x*sin(turn))*1.42);
                float s=length(lean)+.09*rag;
                float up=dot(off,vec2(-.568,.823))+.16*rag;
                float whole=1.-smoothstep(.92,1.02,s);
                foot=max(foot,(1.-smoothstep(1.06,1.26,s))*smoothstep(.10,.42,-up));
                if(whole>body){
                    // Two flat tones and one line under the belly. No modelling.
                    body=whole;
                    belly=max(.55*smoothstep(.40,.58,-up),smoothstep(.76,.90,s)*smoothstep(-.10,.35,-up));
                    back=smoothstep(-.12,.04,up);
                }
            }
        }
    }
    return vec3(max(foot*(1.-body),belly*body),back,body);
}

vec3 stream_paint(vec3 col, vec3 p, vec3 n, float d, float clean, vec4 data, float tooth, float dry){
    float bank=(data.g-.5)*20.;
    // The margin is never the colour of a path. A narrow belt of silt lies
    // between any earth and the water: one pale wash, so that the water stays
    // the brightest thing and the pebbles are the only marks beside it.
    // Each wash stops with an edge. The survey is stored in steps of eight
    // centimetres and a long soft blend would show them as a lattice.
    vec3 silt=mix(vec3(.640,.690,.690),vec3(.885,.840,.715),smoothstep(-.55,.60,dry+.25*tooth));
    float belt=smoothstep(.40,.60,smoothstep(-1.9,-.35,bank)+.17*tooth+.24*dry);
    vec3 earth=mix(col,silt,.88*belt);
    float seen=belt*(1.-smoothstep(14.,30.,d));
    if(bank<1.5 && seen>.01){
        float crowd=.13+.42*smoothstep(-.30,.50,dry)*smoothstep(-1.4,-.30,bank);
        vec3 cob=pebbles(p.xz*2.07,crowd,tooth);
        earth=mix(earth,mix(vec3(.470,.645,.750),vec3(.955,.900,.775),cob.y),cob.z*seen);
        earth*=1.-.44*cob.x*seen;
    }
    // Wet stone is the same stone under one more wash.
    float soak=smoothstep(.42,.60,smoothstep(-.86,.02,bank)+.19*tooth+.12*dry);
    return mix(earth,earth*vec3(.530,.715,.890),clean*soak);
}
