shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap,repeat_disable;
uniform int species = 0;
uniform bool autumn=false;
uniform float wind = 1.;
uniform float light_wrap = .28;
varying float forsythia;
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/d/forest/crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    forsythia=sin(MODEL_MATRIX[3].x*1.9+MODEL_MATRIX[3].z);
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,species==0);
    float phase=TIME*1.52+world_p.x*.78+world_p.z*.41;
    float wave=sin(phase+.54*sin(TIME*1.84+world_p.z*.55))+.46*sin(phase*1.9-world_p.y*1.8);
    float rise=(species==3 || species>=6)? clamp(VERTEX.y,0.,1.9)*.053 : (.032+.007*VERTEX.y)*COLOR.b;
    VERTEX.xz+=wind*rise*vec2(wave, .35*sin(phase+.33));
}
#include "res://art/d/view/clear.gdshaderinc"
const int look_edge = 2;
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec4 leaf=texture(sprays,UV,.04);
    vec2 footprint=fwidth(UV)*vec2(textureSize(sprays,0));
    float mip=clamp(log2(max(1.,max(footprint.x,footprint.y))),0.,5.);

    if(species!=3 && species<6){
        ALPHA=COLOR.a<.5 ? 1. : leaf.a;
        float edge=(species==0 ? .29 : .44);
        ALPHA_SCISSOR_THRESHOLD=mix(edge,.19,smoothstep(10.,40.,length(VERTEX)));
        if(look_edge>0){
            float target=species==0?.29+.022*mip:.44+.01*min(mip,4.);
            float strength=look_edge==1?1.:.48;
            ALPHA_SCISSOR_THRESHOLD=mix(ALPHA_SCISSOR_THRESHOLD,target,strength);
        }
        ALBEDO=vec3(1.);
        vec3 dusk;
        vec3 solar;
        crown_ink(leaf.rgb,COLOR,length(VERTEX),false,normalize(CAMERA_POSITION_WORLD-world_p),dusk,solar);
        EMISSION=dusk;
        direct=solar;
    }else{
        // Retain the established herb and shrub palette for species 3, 6, 7.
        ALPHA=leaf.a;
        ALPHA_SCISSOR_THRESHOLD=mix(.33,.186,smoothstep(8.,34.,length(VERTEX)));
        vec2 q=world_p.xy+world_p.z*vec2(.43,.58);
        float layin=dab(q*.108);
        float dry=dab(q*.548+vec2(.13,.41));
        float brush=layin*.123+dry*.058;
        float key=dot(sun,world_n);
        vec3 block=local_p*vec3(1.61,2.4,1.5);
        float clump=.084*sin(block.y+.8*sin(block.x)+.43*block.z)+.065*cos(block.y*.7+block.z*.42);
        float speck=dot(leaf.rgb,vec3(.37,.45,.18))-.55;
        float volume=dot(sun,normalize(vec3(local_p.x,local_p.y-4.9,local_p.z)));
        float level=.456+volume*.239+(key-.4)*light_wrap*.6+brush+clump+speck*.22;
        vec3 a;vec3 b;vec3 c;
        if (species==6){
            a=ink(188,37,90);b=ink(245,68,119);c=ink(255,138,169);
            level=.15+local_p.y*.445+speck*.81+brush+.091*key;
            if(forsythia>.749){a=ink(197,124,3);b=ink(246,180,3);c=ink(251,218,54);}
            if(leaf.g>leaf.r*1.03){
                a=ink(17,77,75);b=ink(57,127,59);c=ink(127,174,68);
            }
        }else if (species==7){
            a=ink(18,88,84);b=ink(27,155,86);c=ink(135,212,59);
            if(autumn){a=ink(53,91,65);b=ink(110,139,57);c=ink(186,187,78);}
            level=.16+local_p.y*.922+brush+.2*key+.52*speck;
        }else{
            a=ink(206,122,52);b=ink(240,191,102);c=ink(255,234,170);
            level=.45+speck*.72+brush*.74+.15*key+.103*sin(world_p.x*3.+world_p.z)+.36*(local_p.y-1.33);

        }
        // Combine the small leaf strokes into curved tiers, interrupted at the tips.
        vec2 rake=vec2(local_p.x+.36*local_p.z,local_p.y-.17*local_p.x+.19*local_p.z);
        float broken=dab(rake*vec2(.195,.86)+.009*dry);
        float crown=sin(rake.y*3.13+.67*sin(2.46*rake.x)+.62*layin);
        level+=.097*crown+.082*broken;
        vec3 col=lay(a,b,c,level);
        col=mix(col, mix(a,c,clamp(level,0.,1.)),.115);
        col+=vec3(.044,.045,.036)*band(level+dry*.18,.942,.052);
        col+=vec3(.089*speck+brush*.148+dry*.012);
        ALBEDO=vec3(1.);
        float dist=length(VERTEX);
        // Air perspective between ridges. Keep colour around the walker.
        float air=.115*smoothstep(16.,62.,dist)+.24*smoothstep(61.,158.,dist)+.44*smoothstep(148.,357.,dist);
        float lane=world_p.y+dry*2.+7.*layin;
        float cloudbank=(1.-smoothstep(3.,16.,abs(lane-49.)))*smoothstep(85.,145.,dist);
        vec3 mist=mix(ink(55,114,165),ink(99,165,222),smoothstep(27.,105.,dist));
        mist=mix(mist,ink(213,236,249),.97*cloudbank);
        air+=cloudbank*(1.-air)*.76;
        vec3 shadow=col*vec3(.64,.74,.96)+vec3(.02,.042,.08);
        if(species==3)shadow=col*vec3(.91,.845,.82)+vec3(.01,.012,.047);
        float rim=band(.43+clump+brush+.43*volume,.71,.055);
        float tip=band(level+.17*broken+.13*speck,.895,.038);
        vec3 gleam=mix(ink(241,245,135),ink(255,230,170),float(autumn || species==6));
        vec3 lit=mix(col,gleam,tip*(.245))+vec3(.038,.024,-.012)*rim;
        if(species==6)shadow=mix(shadow,col,.44);
        if(species==3)lit=mix(lit,ink(255,213,115),.35);
        shadow=mix(shadow,col,tip*.36);
        EMISSION=mix(shadow,mist,air);
        direct=max(lit-shadow,vec3(0.))*(1.-air);
    }
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.175*band(ATTENUATION,.48,.29);
}
