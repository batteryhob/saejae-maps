shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
uniform int part=0;
uniform float wind=1.0;
varying vec3 n;
varying vec3 q;
varying vec3 direct;
void vertex() {
    q=VERTEX;
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    float phase=TIME*1.41+wp.x*.86+wp.z*.43;
    float breeze=sin(phase)+.35*sin(.54*phase+TIME*1.6+wp.y*.75);
    float gain=(part<2)?.025:.018;
    float h=max(q.y,0.);
    float kick=part==1?.038*UV.y*sin(phase*1.7+TIME*1.9):0.;
    VERTEX.xz+=wind*(h*gain*vec2(breeze,sin(.47*phase+TIME)*.54)+vec2(kick*.24,kick*.19));
    VERTEX.y+=wind*kick;
}
void fragment() {
    vec3 base=COLOR.rgb;
    vec3 normal=normalize(n);
    float light=dot(normal,normalize(vec3(-.44,.75,-.53)));
    float brush=.055*sin(q.y*13.+q.x*6.)+.039*sin(q.z*25.+q.x*14.+q.y*2.);
    float ao=smoothstep(.04,part<2?2.45:.61,q.y);
    float level=light*.44+.21*normal.y+brush+.22*ao;
    vec3 pig;
    if(part==3){
        float lit=smoothstep(-.16,-.05,level);
        pig=mix(base*vec3(.69,.23,.55),base,lit);
        pig+=smoothstep(.66,.72,level)*vec3(.095,.144,.041);
        pig+=smoothstep(.927,.981,dot(normal,normalize(vec3(-.28,.70,-.64))))*vec3(.24,.56,.45);
    }else if(part==2){
        pig=mix(base*vec3(.53,.56,.71),base*vec3(1.13,1.04,1.03),smoothstep(.06,.19,level));
        pig+=vec3(.13,.14,.17)*smoothstep(.73,.83,level);
    }else if(part==0){
        float grain=sin(UV.x*251.+.72*sin(q.y*18.))*.019;
        pig=mix(base*vec3(.39,.66,.82),base,smoothstep(-.13,-.04,level));
        pig+=vec3(.097,.095,.023)*smoothstep(.45,.5,level)+grain;
        pig*=.69+.31*ao;
    }else{
        pig=mix(base*vec3(.28,.64,.91),base,smoothstep(-.26,-.04,level));
        pig=mix(pig,vec3(.68,.92,.16),.45*smoothstep(.42,.64,level));
        pig+=vec3(.081,.069,.015)*smoothstep(.38,.49,abs(UV.x-.5))*.46;
        pig*=.70+.30*ao;
    }
    if(part==3){
        float spot=smoothstep(.954,.988,dot(normal,normalize(vec3(-.28,.70,-.64))));
        pig=mix(vec3(.64,.014,.087),vec3(.99,.059,.055),smoothstep(.085,.18,level));
        pig=mix(pig,vec3(1.,.34,.23),spot*.75);
    }else if(part==1){
        float skip=sin(q.x*13.+q.z*12.7+q.y*2.);
        pig=mix(pig,vec3(.063,.326,.202),.61*(1.-smoothstep(.23,.36,level+.12*skip)));
        pig*=vec3(.80,.98,1.14);
    }else if(part==0){
        pig*=vec3(.78,.93,1.12);
    }
    pig=clamp(pig,0.,1.);
    ALBEDO=vec3(1.);
    EMISSION=pig*vec3(.79,.82,.93);
    direct=pig-EMISSION;
}
void light(){
    DIFFUSE_LIGHT+=direct*.18*smoothstep(.35,.76,ATTENUATION);
}
