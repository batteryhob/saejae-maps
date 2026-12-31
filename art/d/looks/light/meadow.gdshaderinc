// Y-up models, shared by every grass tile. All connected surfaces use the
// same world-space breeze. Tips follow a longer arc, roots remain stationary.
uniform bool autumn=false;
uniform bool spring=false;
uniform float wind=1.;
uniform vec3 tint : source_color=vec3(1.);
// Set by the grass meshes of the spring valley alone. Flower stems share the blade
// role, and a stem drawn out longer would leave its blossom behind.
uniform float tuft=0.;
// Set where _sward() in grove.gd redrew the root as a hand of turf. Its grass role carries
// COLOR R pressure of the stroke, G tone, B kind (0 crown, .5 loose or low leaf),
// UV2 bearing and pitch across the blade, INSTANCE_CUSTOM.ba the rise of the ground.
uniform float sward=0.;
// Shared exposure map. The material also works on its own in the catalogue.
uniform sampler2D site : hint_default_white,filter_linear,repeat_disable;
uniform vec4 site_bounds=vec4(-240.,-432.,474.,726.);
varying vec2 tint_seed;
varying float bank_shadow;
varying float stand; // 0 short turf left open, 1 a full stand
varying vec4 crown;  // outward from the heart of a shrub, 1 on its shell
#include "res://art/shared/season/near_fade.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
#include "res://art/shared/season/sansu_land.gdshaderinc"
#ifndef SAJ_RIME
varying flat vec3 underfoot; // tone of the lawn at the root, how far its brush ran dry, frost of the valley
varying flat vec3 sheen; // the light a gust draws across the turf, one value for the whole tuft
#endif
uniform bool chae_exposure_enabled=true;
void vertex(){
    local_p=VERTEX;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    vec3 anchor=MODEL_MATRIX[3].xyz;
    vec2 g=anchor.xz;
    float size_m=max(.001,length(MODEL_MATRIX[1].xyz));
    float part=floor(UV.y);
    bool sown=sward>.5 && part<.5;
    vec2 rise=vec2(0.);
    if(sown){
        // Rise per metre in the yaw of this root. What steps off it stays on the slope.
        rise=vec2(dot(MODEL_MATRIX[0].xz,INSTANCE_CUSTOM.ba),dot(MODEL_MATRIX[2].xz,INSTANCE_CUSTOM.ba))/size_m;
        // The density of _meadow() in grove.gd. Where it left the sheet open the same
        // hand reaches further. The small tufts along a path keep to themselves.
        float hand=step(.25,COLOR.b);
#ifndef SAJ_RIME
        hand=mix(.42,1.,hand); // the crown opens less than the leaves under it
#endif
        float sweep=sin(.96*g.x-.52*g.y)+.68*sin(.97*g.y+.464*g.x)+.4*sin(2.4*g.x);
        VERTEX.xz*=1.+.45*hand*smoothstep(.55,.80,size_m)*(1.-smoothstep(.20,.95,.72+.29*sweep));
    }
    world_p=(MODEL_MATRIX*vec4(VERTEX.x,VERTEX.y+dot(rise,VERTEX.xz),VERTEX.z,1.)).xyz;
    vec4 survey=textureLod(site,(g-site_bounds.xy)/site_bounds.zw,0.);
    float exposure=survey.b;
    if(!chae_exposure_enabled)exposure=1.;
    bank_shadow=1.-smoothstep(.21,.66,exposure);
#ifndef SAJ_RIME
    underfoot=vec3(.62,0.,ss_frost(anchor));
    if(sown && bank_shadow<.85){
        // The wash and the pull that ss_land() in sansu_land.gdshaderinc lays at this very root.
        // One value for the whole tuft, so the turf keeps the patches of the ground it stands on.
        float reach=length(MAIN_CAM_INV_VIEW_MATRIX[3].xyz-anchor);
        vec2 page=g+vec2(.21,.41)*anchor.y;
        vec2 px=vec2(.0016*reach,0.);
        vec2 py=vec2(0.,.0045*reach);
        mat2 turn=mat2(vec2(.83,-.56),vec2(.56,.83));
        float facing=dot(normalize(vec3(-INSTANCE_CUSTOM.b,1.,-INSTANCE_CUSTOM.a)),SS_SUN);
        float pull=ss_stroke(turn*page,turn*px,turn*py,reach,3.6);
        underfoot.x=.55+.60*(facing-.62)+.17*ss_wash(page,px,py,reach,6.5)+.13*pull;
        underfoot.y=smoothstep(.30,.66,pull)*smoothstep(.34,.70,facing)*(1.-smoothstep(26.,90.,reach));
    }
#endif
    crown=vec4(0.,1.,0.,1.);
    if(part>10.5){
        // The blossoms of a shrub are one round thing before they are petals.
        vec3 outward=(VERTEX-vec3(0.,.64,-.04))/.46;
        crown=vec4(mat3(MODEL_MATRIX)*outward/size_m,length(outward));
    }
    // The same field as _stand() in grove.gd.
    stand=1.;
    if(spring)stand=smoothstep(-.62,.70,sin(.137*g.x+.094*g.y)+.71*sin(.121*g.y-.083*g.x+1.7));
    float phase=.76*g.x+.42*g.y;
    float swell=sin(phase*.56+.6*sin(.76*g.y));
    tint_seed=vec2(swell,sin(1.09*g.y-1.482*g.x+1.79));
    float h=max(0.,VERTEX.y);
    // The front crosses the valley and lays every clump the same way. Tips follow the root a
    // little later, and the flutter that runs up a blade lives only while the wind is in it.
    float gust=sw_gust(g,TIME-.30*h);
#ifndef SAJ_RIME
    sheen=part<4.5?sw_sheen(g,TIME):vec3(1.);
#endif
    float broad=2.*gust-1.;
    float fine=sin(1.93*phase-3.9*TIME+.35*world_p.x-1.7*local_p.y)*mix(.21,1.,smoothstep(.08,.51,h))*(.30+.70*gust);
    float stiff=part>=9.5?.24:1.;
    float lean=.136+.227*h;
    if(part>=1. && part<=3.)lean=.049+.138*h;
    if(part>3.5)lean*=.46;
    // Rotate the displacement back into local space once, preserving the
    // common gust even when neighbouring meshes have independent yaw.
    vec2 flow=h*(SW_WAY*(lean+.096*swell+.142*broad+.038*fine)
               +SW_SIDE*(.097*tint_seed.y+.036*fine));
    // COLOR.a stores the position on the raceme's arch, independent of
    // individual bristle UVs. Their roots stay attached when a gust arrives.
    if(part==3.){
        float s=COLOR.a;
        // The plume is the heaviest part. It is still bowing when the leaves have sprung back.
        flow+=SW_WAY*s*(.105+(.265+.155*(2.*sw_gust(g,TIME-.75)-1.))*s);
    }
    VERTEX=sw_lay(VERTEX,MODEL_MATRIX,wind*stiff*flow);
    if(tuft>0. && part<.5){
        // The wrist lifts. The end of the stroke rises and is drawn out thinner.
        float s=clamp((fract(UV.y)-.065)/.87,0.,1.);
        VERTEX.y+=tuft*.13*h*s*s;
    }
    if(sown && COLOR.b<.75 && dot(UV2,UV2)>0.){
        // A mark is measured on the page. Fine at the feet of the walker, and farther off a
        // blade still keeps about two pixels instead of breaking into sparks.
        float metres=length(MAIN_CAM_INV_VIEW_MATRIX[3].xyz-world_p);
#ifdef SAJ_RIME
        float more=max(0.,.00175*metres/size_m-.0105)*(1.-.62*fract(UV.y));
#else
        // A broad leaf needs no help before some twelve metres.
        float more=max(0.,.00180*metres/size_m-.0250)*(1.-.62*fract(UV.y));
#endif
        VERTEX+=vec3(cos(UV2.x)*cos(UV2.y),sin(UV2.y),sin(UV2.x)*cos(UV2.y))*((2.*UV.x-1.)*more);
    }
#ifdef SAJ_RIME
    VERTEX.y*=mix(.873,.751,smoothstep(.72,1.51,h));
#endif
    VERTEX=brush_aside(VERTEX,MODEL_MATRIX,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    VERTEX.y+=dot(rise,VERTEX.xz);
    VERTEX*=near_scale(g,INSTANCE_CUSTOM.rg);
}

// A tuft is one press of the brush: loaded with jade at the root, lifted into
// yellow light at the tip. The ground under it is the same green, so blades read as
// strokes on it and melt into it with distance instead of sparkling.
void fragment(){
    vec3 v=COLOR.rgb;
    vec3 p=world_p;
    vec2 q=p.xz+.22*p.y;
    float wash=dab(q*vec2(.046,.039));
    float stroke=dab(vec2(.274*q.x+.131*q.y-.081*p.y,.153*q.y+.031*p.y));
    float part=floor(UV.y);
    bool sown=sward>.5 && part<.5;
    float t=clamp((fract(UV.y)-.065)/.87,0.,1.);
    float along=length(vec2(dFdx(t),dFdy(t)));
    float key=dot(sun,world_n);
    float h=local_p.y;
    float distance_m=length(VERTEX);
    float halfpx=min(.43,.64*fwidth(UV.x));
    float rib=abs(UV.x-.5);
    // The comb of a leaf. Its teeth leave the rib and lean toward the tip.
    float comb=7.*t-2.4*rib;
    float comb_px=fwidth(comb);
    float cut=smoothstep(.31,.43,UV.x+.037*t);
    float broad=.6*tint_seed.x+.4*tint_seed.y;
    float value_wash=.132*wash+.068*stroke+.049*tint_seed.x;
    float pool=.52*tint_seed.x+.15*tint_seed.y+.37*wash+.17*stroke-.46*bank_shadow;
    float warm=smoothstep(-.40,.44,pool);
    float level=.115+.47*v.g+.132*t+.17*h+.14*(key-.44)+value_wash+.061*(cut-.5);
    vec3 a;
    vec3 b;
    vec3 c;
    float blossom=0.;
    float rime=0.;
    float cleft=0.;
    float sunward=0.;
#ifdef SAJ_RIME
    rime=.5;
    // 원화 11. Withered blades on snow are straw in the sun and sage in the cold hollows.
    // The blue belongs to the snow around them, only their tips are frosted.
    a=mix(vec3(.265,.355,.330),vec3(.470,.390,.225),warm);
    b=mix(vec3(.530,.615,.460),vec3(.790,.705,.410),warm);
    c=mix(vec3(.890,.930,.850),vec3(.980,.925,.710),warm);
    if(part>.5 && part<3.5){
        a=vec3(.500,.375,.270);
        b=vec3(.880,.700,.450);
        c=vec3(1.,.930,.760);
        level=.06+.35*v.g+.32*t+.086*h+.128*key+value_wash;
    }else if(part>9.5){
        a=vec3(.200,.180,.250);
        b=vec3(.440,.400,.440);
        c=vec3(.880,.930,.970);
        level+=.21*(key-.22)+.04*t;
    }
#else
    a=mix(vec3(.085,.455,.345),vec3(.185,.560,.300),warm);
    b=mix(vec3(.215,.650,.345),vec3(.430,.765,.285),warm);
    c=mix(vec3(.540,.835,.400),vec3(.760,.895,.365),warm);
    if(spring || sown){
        // 원화 9. Malachite over ink in the hollows, gamboge over it in the sun. Shaded
        // grass is a deep green. Azurite made it stand off the lawn like another plant.
        a=mix(vec3(.060,.285,.190),vec3(.175,.455,.180),warm);
        b=mix(vec3(.165,.515,.255),vec3(.400,.705,.245),warm);
        c=mix(vec3(.445,.770,.345),vec3(.700,.890,.400),warm);
        if(part<.5 || part==4.)level+=.21*smoothstep(.34,.96,t)*mix(.6,1.,stand)-.03;
    }
    if(autumn){
        a=mix(vec3(.230,.420,.180),vec3(.470,.380,.130),warm);
        b=mix(vec3(.480,.620,.210),vec3(.810,.620,.180),warm);
        c=mix(vec3(.790,.800,.320),vec3(.990,.820,.330),warm);
    }
    if(part==1.){
        a=vec3(.290,.480,.270);
        b=mix(vec3(.480,.670,.310),vec3(.740,.690,.300),warm);
        c=mix(vec3(.790,.880,.420),vec3(.975,.860,.450),warm);
        level=.021+.43*v.g+.103*t+.193*h+.121*key+value_wash+.083*cut;
    }else if(part==2.){
        a=vec3(.560,.440,.210);
        b=vec3(.860,.680,.320);
        c=vec3(.985,.870,.550);
        level=.162+.42*v.g+.28*t+.11*key+value_wash;
    }else if(part==3.){
        // 원화 12의 억새. Cream lit from behind, straw gold where a barb leaves the rachis.
        a=vec3(.765,.570,.345);
        b=vec3(.950,.835,.625);
        c=vec3(1.,.960,.840);
        level=.051+.51*v.g+.194*t+.23*key+.078*cut+value_wash+.071*broad;
        // Broad barbs close into one feather. Dry hairs part it again near the eye.
        level-=.17*smoothstep(.29,.46,abs(fract(3.*UV.x+.9*t+tint_seed.y)-.5))*(1.-smoothstep(.10,.27,halfpx));
        blossom=.5;
    }else if(part==9. || part==11.){
        a=vec3(.060,.385,.300);
        b=vec3(.205,.610,.325);
        c=vec3(.560,.830,.330);
        if(spring){a=vec3(.045,.275,.185);b=vec3(.170,.525,.245);c=vec3(.560,.820,.295);}
        if(autumn){a=vec3(.260,.360,.160);b=vec3(.530,.540,.210);c=vec3(.800,.720,.290);}
        level=.027+.36*v.g+.105*t+.334*h+.21*key+value_wash+.076*cut;
        if(part==11.)level-=.091;
    }else if(part==10.){
        a=vec3(.215,.130,.150);
        b=vec3(.455,.270,.200);
        c=vec3(.700,.470,.300);
    }else if((part>=5. && part<=8.) || part>=12.){
        blossom=1.;
        a=vec3(.800,.700,.800);
        b=vec3(.975,.945,.930);
        c=vec3(1.,.995,.970);
        if(part==6. || part==8.){
            a=vec3(.860,.450,.020);
            b=vec3(1.,.745,.080);
            c=vec3(1.,.925,.360);
        }
        if(part==7. || part==12.){
            // 원화 9의 철쭉. The one hot colour of the spring valley: carmine in the throat
            // and between the petals, coral where the sun comes through them.
            a=vec3(.520,.045,.165);
            b=vec3(.905,.205,.345);
            c=vec3(1.,.545,.595);
            if(part==7.){
                b=vec3(.965,.375,.500);
                c=vec3(1.,.715,.745);
            }
        }
        if(part==13.){
            a=vec3(.600,.055,.190);
            b=vec3(.960,.400,.410);
            c=vec3(1.,.870,.720);
        }
        if(part==14.){
            float blush=smoothstep(.071,.496,.428*tint_seed.y+.292*wash-.201*h);
            a=vec3(.730,.200,.110);
            b=mix(vec3(1.,.735,.110),vec3(.975,.370,.150),blush);
            c=mix(vec3(1.,.935,.400),vec3(1.,.710,.330),blush);
        }
        level=.027+.38*t+.118*key+.192*h+value_wash+.108*cut;
        if(part==5.)level+=.27;
        if(part==6.)level+=.125;
        if(part==12.){
            // Two lobes meet in a fold, the only place where UV.x runs that far out for its t.
            cleft=max(smoothstep(.36,.80,rib/max(t,.08)),1.-smoothstep(.10,.34,t));
            sunward=dot(normalize(crown.xyz+vec3(.0001)),sun);
            float bell=clamp((v.g-.12)/.54-max(t,.21+.70*t),-.14,.14);
            // Petal, blossom and shrub each keep a dark side. The heart of the shrub is
            // deepest, so the blossoms part instead of closing into one pink body.
            level=.10+.58*t+.10*key+.70*value_wash+.24*(sunward-.30)
                +.26*(smoothstep(.45,1.,crown.w)-.62)+1.05*bell-.34*cleft;
        }
        if(part==14.)level+=.05+.173*(2.*t-1.)+.309*(v.g-.784);
        if(part==8.)level+=.14;
        if(part==15.){
            a=vec3(.285,.200,.610);
            b=vec3(.560,.425,.890);
            c=vec3(.870,.790,1.);
            level+=.10+.23*(t-.5);
        }
    }
#endif
    // The load of each stroke, not of the whole tuft, parts a blade from its neighbour.
    if(sown)level=.045+.60*t+.26*(v.r-.55)+.15*(key-.44)+.85*value_wash+.10*h+.05*(cut-.5);
    // Slope exposure is sampled at the root, never at the moving tip.
    level-=bank_shadow*(.110-.050*smoothstep(.22,.96,h));
    vec3 pigment=lay(a,b,c,level);
    pigment=mix(pigment,mix(a,c,clamp(level,0.,1.)),.30);
#ifndef SAJ_RIME
    vec3 turf=pigment;
#endif
    bool blade=part<.5 || part==4.;
    float near_mark=1.-smoothstep(9.,26.,distance_m);
    // 기준서 1. The line that holds the pine and the stone, on the edge turned from the sun.
    // lee runs 0..1 from that edge to the lit one.
    float hand=.7*stroke+.5*wash;
    float lit_side;
    float line=ss_ribbon(p,UV.x,hand,lit_side);
    float lee=mix(1.-UV.x,UV.x,.5+.5*lit_side);
    if(blade && (spring || sown)){
        float own=sown?v.r:0.;
        // 못머리, 사마귀배, 쥐꼬리. The brush is pressed down at the root and swells, then
        // the wrist lifts and the loaded tongue thins to a hair before the tip. It is loaded
        // on one side only, so every blade has a dark half and a light half.
        float lift=1.-t;
        float tongue=lift*(.50*lift+.17*smoothstep(0.,.16,t));
        float crisp=near_mark*(1.-smoothstep(.12,.40,halfpx));
        float grain=(texture(paper,vec2(UV.x*.31+.73*tint_seed.x+1.7*own,t*.13+.61*tint_seed.y)).r-.57)*3.9;
        float away=.55*lee+.022*sin(3.1*t+2.6*tint_seed.y)+.06*grain*t;
        float edge=.035+halfpx;
        float drawn=1.-smoothstep(tongue-edge,tongue+edge,away);
        // Its hairs part as they leave the paper.
        drawn*=1.-.72*smoothstep(.28,.84,t)*smoothstep(-.10,.55,grain);
        // Too far to see an edge, the same pigment stays as a soft gradation.
        float load=mix(min(1.,2.*tongue),drawn,crisp)*(1.-smoothstep(.80,.98,t));
        float weight=(sown?.50:.64)*mix(.50,1.,stand)*mix(1.,.55,smoothstep(16.,52.,distance_m));
        pigment=mix(pigment,mix(a*.76,mix(a,b,.30),smoothstep(0.,.75,t)),weight*load);
        pigment=mix(pigment,c,.36*(1.-load)*smoothstep(.34,.94,t));
        // A few strokes were pulled with a lighter load and catch the sky.
        pigment=mix(pigment,c,.30*smoothstep(.72,.96,own)*smoothstep(.25,.85,t));
        // Flying white, cool in the hollows and straw gold in the sun.
        float flying=smoothstep(.06,.50,grain+.50*(t-.50))*smoothstep(.34,.80,t);
        vec3 bare=mix(mix(vec3(.620,.880,.560),vec3(.860,.965,.520),warm),vec3(.985,.980,.950),2.*rime);
        pigment=mix(pigment,bare,.24*flying*crisp);
        // Below a few pixels per ribbon only the wash of the ground remains. A field of fine
        // blades keeps its dark foot and light tip there, or it would close into one tone.
        vec3 field=mix(b,c,.34);
        if(sown)field=mix(mix(a,b,.60),mix(b,c,.60),smoothstep(.16,.84,t));
        pigment=mix(pigment,field,max(.50*smoothstep(14.,50.,distance_m),.42*smoothstep(.08,.36,halfpx)));
#ifndef SAJ_RIME
        if(sown){
            // 겹친 먹그늘. Broad leaves close over one another. All that lies under their
            // shoulders is one deep green wash and only what rises out of it takes the sun.
            // The shoulders of a standing blade came down with TURF in grove.gd, a low leaf did not.
            float brow=mix(.33,.44,step(.25,v.b));
            float sunk=(1.-smoothstep(.04,brow,h+.05*stroke))*mix(1.,.50,smoothstep(14.,34.,distance_m));
            pigment*=mix(vec3(1.),vec3(.48,.65,.60),sunk);
            // 원화 9의 양지. The blade is drawn with the wash that is already on the ground. Its
            // foot stays in that tone, the tip comes a little out of it, and the loaded half, the
            // dry hairs and the foot differ from it by a few hundredths instead of by half.
            float soil=mix(underfoot.x,ss_tone(underfoot.x),.74);
            float calm=mix(1.,.55,smoothstep(14.,50.,distance_m));
            turf=ss_lawn(soil+calm*(.17*(t-.25)+.10*(own-.55)+.04*(cut-.5)-.06*load),0.,0.,underfoot.z);
            turf=mix(turf,vec3(.915,.945,.600),.34*underfoot.y);
            turf=mix(turf,bare,.16*flying*crisp);
            turf*=mix(vec3(1.),vec3(.92,.95,.93),sunk);
        }
#endif
    }else if(blade){
        // Loaded root, lifted tip. One dry edge where the brush turned.
        float press=(1.-smoothstep(.10,.62,t))*smoothstep(-.02,.10,h);
        pigment=mix(pigment,a*.90,.40*press*near_mark);
        float seam=1.-smoothstep(.02,.07+halfpx,abs(UV.x-.44-.06*t));
        pigment*=1.-.14*seam*near_mark*(1.-smoothstep(.10,.39,halfpx));
        // Flying white. The brush runs dry on its way out and shows the sunlight.
        float dryness=(texture(paper,vec2(UV.x*.31+.73*tint_seed.x,t*.13+.61*tint_seed.y)).r-.57)*3.9;
        float flying=smoothstep(.02,.46,dryness+.50*(t-.45))*smoothstep(.22,.70,t);
        vec3 bare=mix(vec3(.905,.950,.610),vec3(.985,.980,.950),rime);
        pigment=mix(pigment,bare,.46*flying*near_mark*(1.-smoothstep(.12,.40,halfpx)));
        // Below a few pixels per ribbon only the wash of the ground remains.
        vec3 field=mix(b,c,.30);
        pigment=mix(pigment,field,max(.62*smoothstep(12.,46.,distance_m),.50*smoothstep(.08,.36,halfpx)));
    }
    if(blossom>.75 && (part==5. || part==7. || part==12. || part==13.)){
        // 진달래. Rouge pools in the throat and is drawn out to a chalky lip. A dry nib
        // pulls three veins from the throat and stops short of the edge. Only a petal some
        // twelve pixels long has room for them, on a smaller one they are noise.
        float crisp=near_mark*(1.-smoothstep(.10,.34,halfpx))*(1.-smoothstep(.035,.095,along));
        float fan=min(rib,abs(rib-.27*t));
        float nib=.005+.028*(1.-t);
        float vein=(1.-smoothstep(nib,nib+.020+halfpx,fan))*smoothstep(.05,.16,t)*(1.-smoothstep(.48,.82,t));
        pigment=mix(pigment,a,.44*(1.-smoothstep(.02,.44,t)));
        pigment=mix(pigment,c,.34*smoothstep(.58,.96,t));
        pigment=mix(pigment,a,.42*vein*crisp);
        if(part==12.){
            // 꽃송이 속 깊은 홍색 틈, then the sun through the lips on the open side.
            pigment=mix(pigment,a*vec3(.80,.70,.84),.66*cleft*mix(.55,1.,near_mark));
            pigment=mix(pigment,vec3(1.,.800,.760),.46*(1.-cleft)*smoothstep(.66,.95,t)*smoothstep(.10,.85,sunward));
        }
    }
    if(spring && (part==9. || part==11.)){
        // 고사리. One rib, then short dabs thrown off both sides of it. Each is pressed at
        // the rib and flicked toward the tip.
        float crisp=near_mark*(1.-smoothstep(.22,.62,comb_px));
        float gap=smoothstep(.62,.95,abs(2.*fract(comb)-1.))*smoothstep(.04,.14,rib);
        float spine=1.-smoothstep(.010+.022*(1.-t),.034+.022*(1.-t)+halfpx,rib);
        pigment=mix(pigment,c,.30*smoothstep(.12,.46,rib)*(1.-gap)*crisp);
        pigment=mix(pigment,a*.84,.50*gap*crisp);
        pigment=mix(pigment,a*.74,.55*spine*near_mark);
        pigment=mix(pigment,c,.28*smoothstep(.52,1.,t));
    }
    // Small things are held more lightly than a trunk. A plume of silver grass is a dry
    // brush and hardly has a line, a twig is one already.
    float held=.55;
    if(part==3.)held=.30;
    if(part==10.)held=0.;
    if(blossom>.75){
        // A petal is held round its lip as well.
        float lip=ss_nibline((1.-t)/max(along,.0001),1.,ss_press(hand,.25));
        line=max(line,lip*(1.-smoothstep(.11,.25,along)));
        held=part==12.?.48:.62;
    }
    pigment=ss_hold(pigment,held*line*ss_carry(distance_m));
    pigment*=mix(.84,1.,smoothstep(-.031,.127,h));
    pigment*=mix(vec3(1.),vec3(.78,.91,.97),bank_shadow);
    pigment*=tint;
    vec3 petal_shade=vec3(.800,.665,.860);
    if(part==7. || part==12. || part==13.)petal_shade=vec3(.800,.600,.740);
    vec3 dusk=mix(ss_shade(pigment,rime),pigment*petal_shade+vec3(.012,.012,.030),blossom);
#ifndef SAJ_RIME
    if((spring || sown) && blossom<.25 && part!=10.){
        // 원화 9의 앞쪽 그늘. A shaded leaf stays a deep clear green and keeps its light. Only
        // the hollows lean towards the sky.
        float cool=max(bank_shadow,1.-warm);
        float glow=.52*dot(pigment,vec3(.30,.59,.11))+.055;
        float take=mix(.62,.74,cool);
        dusk=mix(dusk,glow*mix(vec3(.40,1.42,.55),vec3(.28,1.40,.72),cool),take);
    }
#endif
    float deep=bank_shadow;
#ifndef SAJ_RIME
    if(sown){
        // The deep green belongs to the big shades. In the open the sunny side of a blade is the
        // lawn itself, and its shaded side goes half way to the shade of that lawn. E and F lay
        // half of their tint on the ground, so half of it is laid here.
        deep=smoothstep(.35,.85,bank_shadow);
        turf=ss_hold(turf,.18*line*ss_carry(distance_m))*mix(tint,sqrt(tint),tuft);
        dusk=mix(ss_shade(turf,0.),dusk,.5+.5*deep);
        pigment=mix(turf,pigment,deep);
    }
#endif
#ifndef SAJ_RIME
    pigment*=sheen;
    dusk*=sheen;
#endif
    vec4 veil=ss_veil(world_p,distance_m);
    vec3 lit=mix(pigment,veil.rgb,veil.a);
    vec3 shade=mix(dusk,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
    direct*=1.-.52*deep;
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.54,.27);
}
