// A study on the map's own render faces. No vertex displacement or full-screen pass.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D paths : filter_linear,repeat_disable;
uniform vec4 bounds;
uniform float thaw;
uniform float aspect;
uniform bool wall;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
#include "res://art/d/view/jun.gdshaderinc"
#include "res://art/shared/season/mineral.gdshaderinc"

float dab(vec2 q){
    return clamp((texture(paper,q).r-.57)*3.95,-1.,1.);
}

vec3 planes(vec3 a,vec3 b,vec3 c,float v){
    return mix(mix(a,b,smoothstep(.33,.445,v)),c,smoothstep(.66,.765,v))/255.;
}

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
const int look_stone = 2;
#include "res://art/shared/season/stone.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
#include "res://art/shared/season/ground.gdshaderinc"
#include "res://art/shared/season/verge.gdshaderinc"
#define CHAE_GROUND
uniform sampler2D wash_field : filter_linear_mipmap,repeat_disable;
void fragment(){
    vec3 p=world_p;
    vec3 n=normalize(world_n);
    float d=length(VERTEX);
    vec2 h=p.xz+vec2(.21,.41)*p.y;
    vec2 axis=vec2(dot(p.xz,vec2(.81,.57))-.18*p.y,p.y+.28*p.z);
    // Opposed cuts keep the brush from stretching flat on north-west walls.
    vec2 counter=vec2(dot(p.xz,vec2(-.52,.83))+.19*p.y,p.y-.16*p.x);
    float side=smoothstep(.35,.91,abs(dot(n.xz,vec2(.81,.57))));
    float mass=dab(axis*vec2(.023,.011));
    float split=mix(dab(axis*vec2(.105,.026)+.017*mass),dab(counter*vec2(.087,.029)-.029*mass),side);
    float nib=mix(dab(axis*vec2(.29,.084)+.014*split),dab(counter*vec2(.312,.092)+.013*split),side);
    float wash=dab(.034*h);
    float stroke=dab(h*vec2(.165,.079)+.012*wash);
    float fibre=dab(h*vec2(.522,.414)+.014*stroke);
    float pressure=.17*wash+.125*stroke+.046*fibre;
    float sun=dot(n,vec3(-.386,.734,.559));
    vec2 uv=(p.xz-bounds.xy)/bounds.zw;
    vec2 test=min(uv,1.-uv);
    float inside=step(0.,min(test.x,test.y));
    vec4 corridor=texture(paths,uv)*inside;
    float trail=corridor.r;
#ifdef CHAE_GROUND
    // Mask coordinates and the meadow's site_bounds refer to the playable
    // rectangle, not the heightfield's expanded grid or the camera.
    vec4 survey=texture(wash_field,uv);
    float wet=smoothstep(.06,.68,survey.g);
    float dry_ground=wall?0.:inside*(1.-wet);
    if(wash_light>0 && chae_exposure_enabled){
        pressure+=.13*(survey.b-.52)*dry_ground;
    }
#endif
    float light=.49+.46*(sun-.59)+pressure;
    float face=.38+.38*sun+.17*mass+.105*split+.061*nib;
    float up=n.y+.089*mass+.067*stroke+.052*split;
    float soil=smoothstep(.64,.82,up);
    vec3 stone=planes(vec3(37,69,106),vec3(89,117,147),vec3(180,184,179),face);
    float seam=smoothstep(.37,.69,split+.22*nib);
    stone=mix(stone,vec3(.076,.166,.26),.54*seam);
    stone+=.066*nib+.035*split;
    vec3 green=planes(vec3(22,108,93),vec3(82,181,86),vec3(172,223,70),light);
    // Hold cool indigo in the gorge and warm yellow-green on the high pass.
    if(aspect<0.)green=planes(vec3(11,84,95),vec3(36,159,115),vec3(128,223,105),light);
    if(aspect>0.)green=planes(vec3(43,113,80),vec3(125,188,71),vec3(203,225,75),light);
    vec3 straw=planes(vec3(74,103,103),vec3(141,136,89),vec3(230,197,122),light);
    float cold=step(.01,thaw);
    float shoot=smoothstep(.69,1.11,.51+pressure+.41*sun-.33*thaw);
    vec3 field=mix(green,mix(straw,green,shoot),cold);
    float path=trail;
    path=wall?0.:smoothstep(.47,.73,path+.26*stroke+.143*fibre+.11*wash)*smoothstep(.62,.85,n.y);
    vec3 ochre=planes(vec3(104,79,63),vec3(163,125,83),vec3(214,176,120),light);
    float flake=dab(vec2(.78*h.x,1.3*h.y)+stroke*.024);
    float shale=smoothstep(.21,.56,.67*flake+fibre*.6+.56*stroke);
    vec3 chips=mix(vec3(.33,.31,.33),vec3(.76,.68,.52),smoothstep(-.21,.43,flake-.31*fibre));
    ochre=mix(ochre,chips,.69*shale*(1.-smoothstep(14.,42.,d)));
    field=mix(field,ochre,path);
    float garden=wall?.62*soil:soil;
    vec3 col=mix(stone,field,garden)+.055*stroke+.029*fibre;
    float slope=smoothstep(.19,.68,up);
    // Snow lingers on cool sheltered faces. Warm thaw bands surround exposed earth.
    float pool=.34*wash+.15*stroke+.072*fibre+.08*mass+.25*dab(h*.012+.31);
    float deposit=thaw+pool+.22*(.62-sun)+.39*(1.-COLOR.r);
    float snow=cold*slope*smoothstep(.387,.65,deposit)*(1.-.94*path);
    vec3 snow_light=planes(vec3(105,144,211),vec3(167,196,233),vec3(231,241,249),
                            .54+.45*(sun-.35)+pressure*.72)+.032*fibre;
    col*=.68+.32*COLOR.r;
    col=geology(col,p,n,d,mass,split,nib,1.-path,cold);
    col=mineral_wash(col,wash,stroke,fibre,1.-garden,path,d);
    if (look_stone>0) {
        float exposed=(1.-garden)*(1.-path);
        col=jun_stone(col,p,n,sun,nib,exposed,cold);
    }
    col=mix(col,snow_light,snow);
#ifdef CHAE_GROUND
    if(wash_light>0){
        float open=1.-(wall?0.:wet);
        col=chae_bank(col,p,sun,garden*open,path*open,snow,thaw,aspect,.68+.32*COLOR.r);
        if(!wall && chae_verge_enabled){
            // Red in the one-metre reservation drops to zero at 3.05 m.
            // Keep a clean tread, using the unbroken route for the outer
            // shoulder and the brushed path only for the innermost edge.
            float edge=(trail-.60)*3.05;
            float tread=max(path,smoothstep(.51,.76,trail));
            // The alpha-only corridor is a dry gully, not an ochre path.
            // Mark either bank but leave the central walking axis open.
            float gully=corridor.a;
            float margin=smoothstep(.005,.28,max(trail,gully));
            margin*=1.-smoothstep(.59,.78,gully);
            float frost=max(snow,smoothstep(.07,.53,thaw));
            col=chae_verge(col,p,garden*margin,tread,edge,wet,stroke+.33*wash,frost);
        }
        if(!wall && chae_exposure_enabled){
            // Smaller chroma shift in snow and across the ochre trail.
            float shade=dry_ground*(1.-.41*path)*(1.-.28*snow);
            vec3 cast=chae_shadow(col,survey.r,survey.a,stroke,fibre);
            col=mix(col,cast,shade);
            col=chae_contact(col,uv,shade*(.78-.39*survey.a));
        }
    }
#endif
    float air=.105*smoothstep(19.,76.,d)+.35*smoothstep(68.,191.,d)+.38*smoothstep(157.,385.,d);
    float level=p.y-8.*mass-14.*dab(h*.0041);
    float cloud=(1.-smoothstep(1.,16.,min(abs(level-32.),abs(level-93.))))*smoothstep(58.,155.,d);
    float mist=air+(1.-air)*cloud*.55;
    vec3 haze=mix(vec3(.29,.582,.859),vec3(.893,.959,1.),cloud);
    vec3 shade=col*vec3(.60,.728,.88)+vec3(.014,.035,.092);
    shade=mix(shade,col*vec3(.68,.785,.945)+vec3(.015,.032,.066),snow);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade,haze,mist);
    direct=max(col+mix(vec3(.059,.042,-.015),vec3(.011,.005,.012),snow)-shade,vec3(0.))*(1.-mist);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.78,ATTENUATION);
}
