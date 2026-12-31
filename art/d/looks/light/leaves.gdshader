shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. 잎판은 붓을 댈 자리만 알리고, ss_meok()가 수관과 큰 잎 뭉치의 테두리만 두른다.
#ifdef SS_BACK
render_mode cull_disabled, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
varying float size;
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap,repeat_disable;
uniform int species = 0;
uniform bool autumn=false;
uniform bool summer=false;
uniform float wind = 1.;
uniform float light_wrap = .28;
varying float forsythia;
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_crown.gdshaderinc"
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
#ifdef SS_BACK
    vec3 seen=(VIEW_MATRIX*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    size=length(MODEL_MATRIX[1].xyz);
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*sc_volume.xyz,ss_brush(length(seen)),PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.||distance(MODEL_MATRIX[3].xyz,INV_VIEW_MATRIX[3].xyz)>240.)POSITION=vec4(2.,2.,2.,1.);
#endif
}
#include "res://art/d/view/clear.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    float d=length(VERTEX);
#ifdef SS_BACK
    float width=.85*ss_brush(d)*ss_touch(world_p,d)*min(1.,1.4*size);
    float ink=ss_meok(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,width,1.4*size,4.*size,ss_span(.8*size,d,PROJECTION_MATRIX),PROJECTION_MATRIX)*(1.-smoothstep(170.,235.,d));
    if(ink<.04)discard;
    // 꽃나무는 검게 두르지 않는다. 제 꽃빛을 머금은 묽은 먹이다.
    ALBEDO=species==1?mix(ss_sumi(d),vec3(.47,.13,.31),.7):ss_sumi(d);
    ALPHA=ink*ss_load(d)*ss_near_gain(SS_TREE_INK,d);
#else
    vec2 uv_px=fwidth(UV);
    vec2 g=vec2(local_p.x-.41*local_p.z,local_p.y+.13*local_p.x+.116*local_p.z);
    float wash=dab(g*vec2(.064,.102));
    vec3 mass=normalize(sc_volume.xyz+vec3(.0001));
    float v=ss_crown_light(mass,COLOR,wash)+.05*sc_volume.w;
    float soft=.03+.05*smoothstep(12.,60.,d);
    float mask=1.;
    float pix=.01;
    vec3 col=vec3(.5);
    float warm_shade=0.;
    vec2 pad=vec2(local_p.x+.23*local_p.y,local_p.z-.31*local_p.y)*2.7;
    float pad_px=max(length(dFdx(pad)),length(dFdy(pad)));
    if(species==0){
        // Pinus densiflora. Deep jade over indigo, young light on the tips.
        vec3 deep=vec3(.020,.185,.265);
        vec3 body=vec3(.035,.385,.365);
        vec3 lightc=vec3(.190,.610,.425);
        vec3 shoot=vec3(.580,.810,.360);
        if(COLOR.a>=.5){
            vec2 card=vec2((UV.x/.5016-.483)*2.,(1.-UV.y/.4785)*1.9);
            pix=max(uv_px.x*3.99,uv_px.y*3.97);
            float reach;
            float gap;
            float pool;
            float twig;
            ss_needles(card,pix,COLOR.g,mask,reach,gap,pool,twig);
            float near_mark=1.-smoothstep(.018,.055,pix);
            float value=v+.40*(reach-.62)-.34*pool-.36*near_mark*gap;
            col=ss_ramp(deep,body,lightc,shoot,value,soft);
            if(twig>mask){
                col=mix(vec3(.210,.110,.130),vec3(.640,.325,.165),smoothstep(.35,.6,v));
                mask=twig;
            }
        }else{
            // Modelled underlayers and single needles of the nearest trees.
            // A pad is a pool of ink with wheels of needles written over it.
            float needle=step(.21,COLOR.a);
            float wheel=(1.-needle)*(.44*ss_wheels(pad,pad_px)-.13);
            col=ss_ramp(deep,body,lightc,shoot,v-.12+.26*needle*COLOR.b+wheel,soft);
        }
    }else if(species==1){
        // Cherry. Sunlit white petals over a clear rose underpainting.
        vec3 deep=vec3(.850,.310,.505);
        vec3 body=vec3(.985,.545,.685);
        vec3 lightc=vec3(1.,.765,.825);
        vec3 shoot=vec3(1.,.950,.940);
        warm_shade=1.;
        if(COLOR.a>=.5){
            vec2 card=vec2(((UV.x-.5088)/.4904-.5)*2.,(1.-UV.y/.4769)*2.);
            pix=max(uv_px.x*4.08,uv_px.y*4.19);
            float tone;
            float heart;
            float twig;
            ss_dabs(card,pix,3.7,COLOR.g,1,mask,tone,heart,twig);
            float near_mark=1.-smoothstep(.03,.12,pix);
            col=ss_ramp(deep,body,lightc,shoot,v+.13+tone*(.35+.65*near_mark),soft);
            col=mix(col,vec3(.840,.190,.385),.60*near_mark*(1.-smoothstep(.08,.36,heart)));
            if(twig>mask){
                col=vec3(.330,.190,.205);
                mask=twig;
            }
        }else{
            col=mix(body,shoot,smoothstep(.04,.34,COLOR.b+.06*wash));
            col=mix(deep,col,smoothstep(.12,.42,v+.10));
        }
    }else if(species==5){
        // Oak and its kin in spring, or turning.
        vec3 deep=vec3(.070,.380,.290);
        vec3 body=vec3(.270,.655,.285);
        vec3 lightc=vec3(.610,.840,.270);
        vec3 shoot=vec3(.900,.950,.420);
        if(summer){
            // Closed oak canopy over the summer ravines, light catches the last tier.
            deep=vec3(.035,.282,.270);
            body=vec3(.118,.521,.290);
            lightc=vec3(.418,.752,.282);
            shoot=vec3(.777,.925,.402);
        }
        if(autumn){
            deep=vec3(.520,.200,.095);
            body=vec3(.845,.395,.110);
            lightc=vec3(.975,.640,.180);
            shoot=vec3(1.,.850,.400);
        }
        vec2 card=vec2((UV.x/.4976-.5)*2.,(1.-(UV.y-.5016)/.492)*2.);
        pix=max(uv_px.x*4.02,uv_px.y*4.07);
        float tone;
        float heart;
        float twig;
        ss_dabs(card,pix,3.2,COLOR.g,2,mask,tone,heart,twig);
        float near_mark=1.-smoothstep(.03,.12,pix);
        col=ss_ramp(deep,body,lightc,shoot,v+.04+tone*(.35+.65*near_mark),soft);
        if(twig>mask){
            col=mix(vec3(.190,.145,.170),vec3(.560,.410,.270),smoothstep(.35,.6,v));
            mask=twig;
        }
    }else{
        // The other atlas sprays keep their own cutout and take the palette.
        vec4 leaf=texture(sprays,UV,.04);
        float luma=dot(leaf.rgb,vec3(.31,.56,.13));
        mask=(leaf.a-.36)*.05;
        pix=.004;
        // The plant's own brush. What the atlas holds darker than its wet wash is a line
        // of this plant: the veins and speckled throat of jindallae, the comb of a fern.
        float own=0.;
        if(species>=6)own=clamp(4.*(luma-dot(texture(sprays,UV,3.).rgb,vec3(.31,.56,.13))),-1.,1.)*(1.-smoothstep(10.,30.,d));
        vec3 deep=vec3(.600,.105,.090);
        vec3 body=vec3(.900,.230,.115);
        vec3 lightc=vec3(.985,.500,.200);
        vec3 shoot=vec3(1.,.780,.420);
        if(species==4){deep=vec3(.680,.390,.060);body=vec3(.945,.640,.100);lightc=vec3(1.,.815,.250);shoot=vec3(1.,.930,.540);}
        if(species==3){deep=vec3(.650,.500,.330);body=vec3(.870,.740,.520);lightc=vec3(.975,.890,.700);shoot=vec3(1.,.965,.860);}
        if(species==6){
            deep=vec3(.690,.075,.330);body=vec3(.955,.225,.455);lightc=vec3(1.,.500,.640);shoot=vec3(1.,.790,.850);
            if(leaf.g>leaf.r*1.03){deep=vec3(.035,.330,.320);body=vec3(.200,.620,.320);lightc=vec3(.610,.850,.300);shoot=lightc;}
        }
        float frond=0.;
        if(species==7){
            deep=vec3(.025,.310,.320);body=vec3(.130,.580,.350);lightc=vec3(.500,.825,.300);shoot=vec3(.860,.945,.390);
            // Root to tip along the painted stalk. Heavy jade below, young light above.
            frond=.22*(clamp(dot(UV-vec2(.742,.490),vec2(.833,-1.725)),0.,1.)-.42);
        }
        warm_shade=species==7?0.:.8;
        col=ss_ramp(deep,body,lightc,shoot,.46+.7*(luma-.45)+.18*dot(world_n,sun)+.10*wash+frond,.05);
        if(species>=6){
            col=mix(col,deep*.92,.58*smoothstep(.10,.62,-own));
            col=mix(col,shoot,.26*smoothstep(.12,.70,own));
            // 기준서 1. The cut edge of a low plant takes the same line as its stem and stones.
            float rim=(leaf.a-.36)/max(length(vec2(dFdx(leaf.a),dFdy(leaf.a))),.0001);
            col=ss_hold(col,.55*ss_nibline(rim,1.,ss_press(wash,dot(world_n,sun)))*ss_carry(d));
        }
    }
    ALPHA=smoothstep(-pix,pix,mask);
    ALPHA_SCISSOR_THRESHOLD=.46;

    vec4 veil=ss_veil(world_p,d);
    // Blossom in shade turns violet under the sky and keeps its glow.
    vec3 dusk=mix(ss_shade(col,0.),col*vec3(.800,.665,.860)+vec3(.012,.012,.030),warm_shade);
    // Fern stands in the same jade shade as the grass around it.
    if(species==7)dusk=mix(dusk,(.52*dot(col,vec3(.30,.59,.11))+.055)*vec3(.12,1.41,1.06),.55);
    vec3 lit=mix(col,veil.rgb,veil.a);
    vec3 shade=mix(dusk,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
#endif
}
#ifndef SS_BACK
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.48,.27);
}
#endif
