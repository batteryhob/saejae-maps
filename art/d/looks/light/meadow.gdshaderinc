// Y-up models, shared by every grass tile. All connected surfaces use the
// same world-space breeze. Tips follow a longer arc, roots remain stationary.
uniform bool autumn=false;
uniform bool spring=false;
uniform float wind=1.;
uniform vec3 tint : source_color=vec3(1.);
// Shared exposure map. The material also works on its own in the catalogue.
uniform sampler2D site : hint_default_white,filter_linear,repeat_disable;
uniform vec4 site_bounds=vec4(-240.,-432.,474.,726.);
varying vec2 tint_seed;
varying float bank_shadow;
#include "res://art/shared/season/near_fade.gdshaderinc"
// The hanji wash and tint seeds were sampled on the original stand, before
// wind. Use those samples as a field of pigment shared by neighbouring tufts.
// Role numbers and the root-to-tip coordinate come from brushmeadow/meadow.py.
void grass_wash(float part, float pool, inout vec3 a, inout vec3 b, inout vec3 c){
    float gold=smoothstep(-.30,.40,pool);
#ifdef SAJ_RIME
    // Frost reads blue on the shady bank, ochre on exposed dry stems.
    a=mix(a,mix(ink(70,102,151),ink(151,115,77),gold),.72);
    b=mix(b,mix(ink(151,182,214),ink(239,195,132),gold),.66);
    c=mix(c,mix(ink(222,243,255),ink(255,244,198),gold),.62);
#else
    if(part<.5 && !autumn){
        // Deep malachite below, young yellow-green splashes on the high side.
        a=mix(a,mix(ink(8,78,79),ink(45,133,72),gold),.84);
        b=mix(b,mix(ink(18,147,102),ink(125,201,60),gold),.81);
        c=mix(c,mix(ink(77,213,122),ink(206,240,83),gold),.79);
    }else if(part>=1. && part<=3.){
        a=mix(a,ink(105,84,66),.34);
        b=mix(b,mix(ink(149,151,87),ink(231,175,79),gold),.43);
        c=mix(c,ink(255,241,175),.17+.28*gold);
    }
#endif
}

// A broad pressure stroke follows the leaf roll. End one side earlier and
// let its other edge split into the dry tip. Never draw a line on the screen.
vec3 grass_tip(vec3 pigment, vec3 bone, vec2 uv, float t, float tooth,
               float halfpx, float key, float pool){
    float crease=uv.x+.23*(t-.5)+.095*tooth;
    float side=smoothstep(.43-halfpx,.54+halfpx,crease);
    float split=mix(side,.46,smoothstep(.22,.42,halfpx));
    float loaded=smoothstep(.25,.79,key+.34*pool+.12*tooth);
    float start=.83-.43*split-.19*loaded+.11*tooth;
    float tip=smoothstep(start-.055-.27*halfpx,start+.08+.27*halfpx,t);
    // Keep an ink seam under the folded stroke, then lift with a bone tint.
    vec3 fold=pigment*mix(vec3(.74,.82,.97),vec3(1.),smoothstep(.0,.56,t+.23*split));
    return mix(fold,bone,tip*(.08+.36*loaded));
}

#include "res://art/shared/season/tuft.gdshaderinc"
uniform bool chae_exposure_enabled=true;
void vertex(){
    local_p=VERTEX;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    vec3 anchor=MODEL_MATRIX[3].xyz;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    vec2 g=anchor.xz;
    float exposure=textureLod(site,(g-site_bounds.xy)/site_bounds.zw,0.).b;
    if(!chae_exposure_enabled)exposure=1.;
    bank_shadow=1.-smoothstep(.21,.66,exposure);
    float phase=.76*g.x+.42*g.y;
    float swell=sin(phase*.56+.6*sin(.76*g.y));
    tint_seed=vec2(swell,sin(1.09*g.y-1.482*g.x+1.79));
    float broad=sin(phase+TIME*1.52+.44*sin(1.11*TIME+g.y*.48));
    float fine=sin(phase*1.93+TIME*2.7+.35*world_p.x-1.7*local_p.y);
    float h=max(0.,VERTEX.y);
    if(look_grass>=3){
        // A slow front moves a clump together. Local flutter only peaks
        // near the tips. Both coefficients stay in the old [-1,1] range.
        float front=sin(.48*phase+TIME*.96+.52*tint_seed.x);
        broad=mix(broad,front,.57);
        fine*=mix(.21,.91,smoothstep(.08,.51,h))*(.8+.2*front);
    }
    float part=floor(UV.y);
    float stiff=part>=9.5?.24:1.;
    float lean=.136+.227*h;
    if(part>=1. && part<=3.)lean=.049+.138*h;
    if(part>3.5)lean*=.46;
    // Rotate the displacement back into local space once, preserving the
    // common gust even when neighbouring meshes have independent yaw.
    vec2 direction=vec2(.904,.427);
    vec2 flow=h*(direction*(lean+.096*swell+.119*broad+.038*fine)
               +vec2(-.427,.904)*(.097*tint_seed.y+.036*fine));
    // COLOR.a stores the position on the raceme's arch, independent of
    // individual bristle UVs. Their roots stay attached when a gust arrives.
    if(part==3.){
        float s=COLOR.a;
        flow+=direction*s*(.124+(.368+.063*broad)*s);
    }
    vec2 local=vec2(dot(MODEL_MATRIX[0].xz,flow),dot(MODEL_MATRIX[2].xz,flow))/max(.001,length(MODEL_MATRIX[0].xyz));
    VERTEX.xz+=wind*stiff*local;
#ifdef SAJ_RIME
    VERTEX.y*=mix(.873,.751,smoothstep(.72,1.51,h));
#endif
    VERTEX*=near_scale(g,INSTANCE_CUSTOM.rg);
}
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec3 v=COLOR.rgb;
    vec3 p=world_p;
    vec2 q=p.xz+.22*p.y;
    // One large wash joins bunches under the same slope. Sparse, elongated
    // streaks run through the whole fan before it breaks into individual tips.
    float wash=dab(q*vec2(.046,.039));
    float stroke=dab(vec2(.274*q.x+.131*q.y-.081*p.y,.153*q.y+.031*p.y));
    float tooth=dab(vec2(.767*q.x+.34*q.y-.41*p.y,.31*p.y+.45*q.y));
    float value_wash=.132*wash+.068*stroke+.028*tooth+.049*tint_seed.x;
    float part=floor(UV.y);
    float t=clamp((fract(UV.y)-.065)/.87,0.,1.);
    float key=dot(sun,world_n);
    float h=local_p.y;
    float distance_m=length(VERTEX);
    // Slightly off-centre pressure line, antialiased at long distance.
    float halfpx=min(.43,.64*fwidth(UV.x));
    float seam=1.-smoothstep(.019,.059+halfpx,abs(UV.x-.431-.067*t-.032*tooth));
    seam*=1.-smoothstep(.10,.39,halfpx);
    float cut=smoothstep(.31,.43,UV.x+.096*tooth+.037*t);
    float broad=.6*tint_seed.x+.4*tint_seed.y;
    float level=.115+.47*v.g+.132*t+.17*h+.14*(key-.44)+value_wash+.061*(cut-.5);
    vec3 a,b,c;
    vec3 reflected=vec3(.564,.696,.87);
    vec3 shadow_ink=ink(1,7,23);
    vec3 bone=ink(232,246,142);
    float vein_strength=.19;
#ifdef SAJ_RIME
    a=ink(126,149,184);b=ink(207,214,220);c=ink(255,253,244);
    if(part>.5 && part<3.5){
        a=ink(111,116,143);b=ink(206,180,146);c=ink(254,238,199);
        level=.06+.35*v.g+.32*t+.086*h+.128*key+value_wash;
    }else if(part>9.5){
        a=ink(74,70,95);b=ink(132,130,142);c=ink(235,244,251);
        level+=.21*(key-.22)+.04*t;
    }else {
        float straw=smoothstep(-.30,.44,broad+.4*wash);
        a=mix(a,ink(118,130,164),straw);
        b=mix(b,ink(219,201,170),straw);
        c=mix(c,ink(255,244,220),straw);
    }
    bone=ink(255,255,255);
    reflected=vec3(.75,.82,.955);
    shadow_ink=ink(2,7,18);
#else
    a=ink(21,123,89); b=ink(69,186,84); c=ink(158,225,84);
    if(autumn){
        a=ink(61,131,75); b=ink(129,186,72); c=ink(203,219,83);
        float amber=smoothstep(-.46,.63,broad+.48*wash);
        b=mix(b,ink(185,173,68),.66*amber);
        c=mix(c,ink(255,199,66),.868*amber);
        bone=ink(255,234,143);
        reflected=vec3(.607,.711,.825);
    }else{
        float cool=smoothstep(-.24,.42,-broad-.38*wash+.085*(1.-t));
        b=mix(b,ink(32,169,94),.87*cool);
        c=mix(c,ink(94,221,105),.62*cool);
        if(spring){
            b=mix(b,ink(104,199,77),.46);
            c=mix(c,ink(182,229,83),.54);
        }
    }
    if(part==1.){
        // Narrow leaves of Miscanthus grow from the olive crown.
        float warm=.56+.44*broad;
        a=ink(71,124,71);b=mix(ink(111,166,69),ink(175,168,75),warm);
        c=mix(ink(198,213,94),ink(242,199,94),warm);
        level=.021+.43*v.g+.103*t+.193*h+.121*key+value_wash+.083*cut;
    }else if(part==2.){
        a=ink(107,128,65);b=ink(201,169,86);c=ink(250,211,134);
        level=.162+.42*v.g+.28*t+.11*key+value_wash;
    }else if(part==3.){
        // Each tapered raceme has its own amber base and unpainted silver tip.
        a=ink(175,112,65);b=ink(240,190,98);c=ink(255,235,163);
        level=.051+.51*v.g+.194*t+.23*key+.078*cut+value_wash+.071*broad;
        bone=ink(255,250,211);
        reflected=vec3(.757,.761,.803);
        shadow_ink=ink(4,1,13);
        vein_strength=.37;
    }else if(part==9. || part==11.){
        a=ink(13,86,84); b=ink(28,150,90); c=ink(111,203,62);
        if(autumn){a=ink(40,102,76);b=ink(117,151,66);c=ink(183,185,70);}
        level=.027+.36*v.g+.105*t+.334*h+.21*key+value_wash+.076*cut;
        if(part==11.)level-=.091;
        vein_strength=.12;
    }else if(part==10.){
        a=ink(54,48,70);b=ink(104,73,71);c=ink(156,115,72);
        vein_strength=.03;
    }else if((part>=5. && part<=8.) || part>=12.){
        // Bells below the tree canopy and small white and yellow ray florets.
        a=ink(219,159,158);b=ink(255,237,210);c=ink(255,255,247);
        if(part==6. || part==8.){
            a=ink(196,78,22);b=ink(250,163,36);c=ink(255,226,90);
        }
        if(part==7. || part==12.){
            a=ink(175,32,87);b=ink(240,75,116);c=ink(255,142,161);
            if(part==7.){
                b=ink(255,119,155);
                if(!spring && !autumn){
                    a=ink(177,88,119);b=ink(255,175,177);c=ink(255,239,222);
                }
            }
        }
        if(part==13.){
            a=ink(160,28,64);b=ink(245,91,120);c=ink(255,217,167);
        }
        if(part==14.){
            // Weigela flowers develop a warm red blush as they open.
            float blush=smoothstep(.071,.496,.428*tint_seed.y+.292*wash-.201*h);
            a=ink(159,52,39);
            b=mix(ink(249,183,28),ink(246,83,36),blush);
            c=mix(ink(255,236,91),ink(255,175,71),blush);
        }
        level=.027+.38*t+.118*key+.192*h+value_wash+.108*cut;
        if(part==5.)level+=.27;
        if(part==6.)level+=.125;
        if(part==12.)level+=.149*(2.*t-1.)+.316*(v.g-.435);
        if(part==14.)level+=.05+.173*(2.*t-1.)+.309*(v.g-.784);
        if(part==8.)level+=.14;
        if(part==15.){
            // Lilac trumpets at the upper end of a broad-leaf crown.
            a=ink(70,53,127);b=ink(151,113,207);c=ink(227,204,255);
            level+=.10+.23*(t-.5);
        }
        reflected=vec3(.901,.793,.899);
        shadow_ink=ink(4,4,12);
        bone=ink(255,238,199);
        vein_strength=.13;
    }
#endif
    float pool=.52*tint_seed.x+.15*tint_seed.y+.37*wash+.17*stroke-.46*bank_shadow;
    if(look_grass>=1 && part<3.5)grass_wash(part,pool,a,b,c);
    // Slope exposure is sampled at the root, never at the moving tip.
    level-=bank_shadow*(.168-.061*smoothstep(.22,.96,h));
    float fine=1.-smoothstep(4.,14.,distance_m);
    float dry=band(level+.081*tooth,.924,.043);
    float glint=(dry*.21+vein_strength*seam*fine)*smoothstep(.12,.59,t);
    vec3 pigment=lay(a,b,c,level);
    pigment=mix(pigment,mix(a,c,clamp(level,0.,1.)),.164);
    pigment+=vec3(.022,.019,.016)*(stroke+.45*tooth);
    pigment=mix(pigment,bone,glint);
    if(look_grass>=2 && part<3.5){
        pigment=grass_tip(pigment,bone,UV,t,tooth,halfpx,key,pool);
    }
    // These are opaque ribbons. Reduce subpixel pigment contrast on
    // foreshortened blades without widening or fading their silhouette.
    if(look_grass>=3 && part<3.5){
        float thin=smoothstep(.18,.42,halfpx);
        vec3 soft=mix(mix(a,b,smoothstep(.12,.52,level)),c,smoothstep(.52,.94,level));
        pigment=mix(pigment,soft,.55*thin);
    }
    // Below a few pixels per ribbon, carry the local clump's hue and value.
    // Keep broad blades and the silhouette at full resolution.
    if(look_grass>=4 && part<.5){
        float fine_leaf=smoothstep(.058,.34,halfpx);
        vec3 body=mix(b,c,.16);
        pigment=mix(pigment,body,.61*fine_leaf);
    }
    if(wash_grass>0 && part<3.5 && !autumn){
        pigment=tuft_pigment(pigment,part,UV,t,halfpx,pool,wash,stroke,key,tint.r);
    }
    pigment*=mix(.79,1.,smoothstep(-.031,.127,h));
    pigment*=mix(vec3(1.),vec3(.799,.879,.977),bank_shadow);
    vec3 shade=pigment*reflected+shadow_ink;
    vec3 lit=pigment+vec3(.052,.031,.007)*band(level+.047*tooth,.84,.05);
    float air=.206*smoothstep(12.,43.,distance_m);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade*tint,ink(116,173,201),air);
    direct=max((lit-shade)*tint,vec3(0.))*(1.-air)*(1.-.52*bank_shadow);
}
void light(){
    DIFFUSE_LIGHT+=direct*.196*band(ATTENUATION,.54,.27);
}
