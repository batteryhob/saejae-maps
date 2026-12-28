shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform int family = 0;
uniform bool spring = false;
uniform bool autumn = false;
uniform bool winter = false;
uniform float wind = 1.;
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    if(family==2)VERTEX.y+=.90*(1.-smoothstep(0.,2.4,VERTEX.y));
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,false);
    float phase=TIME*1.52+world_p.x*.78+world_p.z*.41;
    float wave=sin(phase+.54*sin(TIME*1.84+world_p.z*.55))+.46*sin(phase*1.9-world_p.y*1.8);
    float rise=COLOR.b*(.021+.006*VERTEX.y);
    if(family==2 && COLOR.a<.5)rise=COLOR.b*COLOR.b*.194;
    VERTEX.xz+=(winter?.36:1.)*wind*rise*vec2(wave, .35*sin(phase+.33));
}

#include "res://art/d/view/clear.gdshaderinc"
const int look_edge = 2;
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    // A row of alternating simple leaves follows a crooked central stem.
    // The local blade coordinate gives the vein, ribs and shallow serration.
    bool tassel=family==2 && COLOR.a<.5;
    bool primary=tassel? COLOR.a>.29 : COLOR.a>.84;
    if(winter && !primary)discard;
    float t=UV.y;
    float grain=COLOR.g-.5;
    float phase=COLOR.g*6.283;
    float signed_side=(UV.x-.5)*2.-t*.047*sin(t*8.+phase);
    float side=sign(signed_side);
    float x=abs(signed_side);
    float rows=family==0?5.:(family==1?4.:(tassel?11.:6.));
    float spacing=.666/rows;
    float lift=(family==0?.146:(family==1?.126:(tassel?.126:.221)));
    float start=.063+.17*side*spacing;
    float u=t-start-lift*x;
    float row=clamp(floor(u/spacing+.5),0.,rows-1.);
    float centre=row*spacing;
    float seed=sin(row*3.81+phase+side*.819);
    float width=(.904+.079*seed)*(1.-.326*centre-.136*centre*centre);
    float reach=x/width;
    float local_y=u-centre-(.32*seed+.24*side)*reach*(1.-reach)*spacing;
    float fold=local_y/spacing;
    float broad=clamp(4.*reach*(1.-reach),0.,1.);
    float thickness=family==0?.465:(family==1?.512:(tassel?.286:.32));
    float tooth=fract(reach*(family==1?9.:7.)+side*.19);
    float edge=thickness*mix(broad,sqrt(broad),family==1?.73:.41);
    edge*=1.+(family==2?.048:.171)*(.48-tooth);
    float blade=min(min(reach,1.-reach),edge-abs(fold))*spacing;
    float top=(t-.624)/.364;
    float tip=min(min(top,1.-top),.716*(4.*top*(1.-top))-x*(family==2?4.3:2.33))*.136;
    blade=max(blade,tip);
    float vein=(1.-smoothstep(.007,.032,abs(fold)))*broad;
    float rib=abs(fract(reach*7.26-abs(fold)*1.43)-.5);
    float bark=(winter?.029:.021)*(1.-.713*t)-x;
    float twig=bark*.46;
    bool dried=false;
    if(winter){
        // The small winter fork stays attached to the parent bough.
        float y=t-.375;
        float shoot=min(min(y,.48-y),.016-abs(signed_side-y*1.135));
        float off=min(min(y-.15,.37-y),.014-abs(signed_side+(y-.15)*1.83));
        twig=max(twig,max(shoot,off)*.39);
        dried=family!=2 && grain>.446 && row<1.6;
        if(!dried)blade=-.2;
    }
    if(look_edge==2 && !winter){
        float tiny=smoothstep(.22,.74,fwidth(t)/spacing);
        float bundle=spacing*(.72-abs(fold))*smoothstep(.029,.36,broad);
        float taper=min(min(t-.089,.75-t),(.79-.21*t-x)*.12);
        blade=mix(blade,max(blade,min(bundle,taper)),tiny*(tassel?.87:.65));
    }
    float mask=max(blade,twig);
    float dist=length(VERTEX);
    float aa=clamp(fwidth(mask)*.7,.0002,.017);
    ALPHA=smoothstep(-aa,aa,mask);
    ALPHA_SCISSOR_THRESHOLD=mix(.487,.256,smoothstep(9.,52.,dist));
    vec3 n=normalize(world_n);
    vec3 p=local_p;
    vec2 g=vec2(p.x-.41*p.z,p.y+.13*p.x+.116*p.z);
    float wash=dab(g*vec2(.073,.159));
    float sweep=dab(g*vec2(.188,.591)+wash*.012);
    float rough=dab((g+vec2(.31,.18))*vec2(.461,1.306));
    float plane=dot(sun,normalize(vec3(p.x,p.y-4.1,p.z)+.0001));
    float contour=sin(p.y*3.07+.45*p.x+.45*p.z+.65*sin(2.07*p.x-.74*p.z)+.36*wash);
    float light=.48+.221*plane+.14*(dot(n,sun)-.41)+.461*(COLOR.r-.487);
    light+=.091*grain+.095*contour+.164*wash+.097*sweep+.049*rough+.11*(COLOR.b-.41);
    light+=.068*seed+.026*vein;
    if(family==1)light+=.032*band(rib,.39,.066);
    vec3 a,b,c,d;
    if(family==0){
        a=ink(22,76,80);b=ink(44,139,84);c=ink(135,207,67);d=ink(239,236,107);
        if(spring){
            a=ink(14,101,95);b=ink(64,171,89);c=ink(164,222,72);d=ink(249,249,157);
        }
        if(autumn){
            a=ink(127,41,26);b=ink(219,61,23);c=ink(255,131,27);d=ink(255,213,81);
        }
    }else if(family==1){
        a=ink(13,52,68);b=ink(18,107,93);c=ink(77,173,92);d=ink(188,220,89);
        if(spring){
            a=ink(19,81,76);b=ink(41,143,80);c=ink(122,194,81);d=ink(223,234,121);
        }
        if(autumn){
            a=ink(102,61,41);b=ink(185,88,26);c=ink(236,161,46);d=ink(253,230,99);
        }
    }else{
        a=ink(26,86,84);b=ink(74,152,91);c=ink(167,212,83);d=ink(236,243,152);
        if(spring){
            a=ink(42,108,87);b=ink(118,186,77);c=ink(189,228,92);d=ink(250,243,133);
        }
        if(autumn){
            a=ink(89,80,54);b=ink(163,141,32);c=ink(235,196,45);d=ink(255,242,104);
        }
        light+=tassel? .104*t-.026:.047;
    }
    if(look_crown>=1 && !winter)light=sc_group(light,COLOR,wash,sun);
    vec3 paint=mix(a,b,band(light,.36,.049));
    paint=mix(paint,c,band(light,.679,.051));
    paint=mix(paint,d,.777*band(light+.09*sweep,.928,.059));
    paint=mix(paint,mix(a,c,clamp(light,0.,1.)),.155);
    paint+=.024*sweep+.018*rough+.024*vein;
    if(look_crown>=2 && !winter && !autumn){
        paint=sc_ramp(paint,light,sweep,false,false,false);
        if(look_crown>=3)paint=sc_glaze(paint,normalize(CAMERA_POSITION_WORLD-world_p),sun,light,COLOR.b,dist,false);
    }
    if(twig>blade){
        paint=mix(ink(51,46,54),ink(137,88,46),band(light,.414,.051));
        if(winter)paint=mix(ink(37,56,94),ink(113,153,196),band(light,.637,.07));
    }else if(winter){
        paint=mix(ink(123,76,52),ink(227,136,68),band(light,.426,.062));
    }
    float air=.115*smoothstep(16.,62.,dist)+.24*smoothstep(61.,158.,dist)+.44*smoothstep(148.,357.,dist);
    float lane=world_p.y+sweep*2.+7.*wash;
    float cloudbank=(1.-smoothstep(3.,16.,abs(lane-49.)))*smoothstep(85.,145.,dist);
    vec3 mist=mix(ink(55,114,165),ink(99,165,222),smoothstep(27.,105.,dist));
    if(winter)mist=mix(ink(116,159,211),ink(187,218,248),smoothstep(42.,201.,dist));
    mist=mix(mist,ink(213,236,249),.97*cloudbank);
    air+=cloudbank*(1.-air)*.76;
    vec3 base=paint*(autumn?vec3(.904,.764,.848):vec3(.684,.798,.912))+ink(6,7,17);
    ALBEDO=vec3(1.);
    EMISSION=mix(base,mist,air);
    direct=max(paint-base,vec3(0.))*(1.-air);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.211*band(ATTENUATION,.48,.28);
}
