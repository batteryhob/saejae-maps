// Crown value stays in whole, ascending planes, with a secondary dry stroke.
// Vertex colour encodes proximity to an exposed crown, fan hue, flexible tip
// and either an atlas spray or a modelled lobe/needle. Positions before wind.
void crown_ink(vec3 leaf, vec4 codes, float dist, bool snow, vec3 eye,
               out vec3 shade_out, out vec3 light_out) {
    vec3 n=normalize(world_n);
    vec3 p=local_p;
    vec2 g=vec2(p.x-.41*p.z,p.y+.13*p.x+.116*p.z);
    float soot=dab(g*vec2(.064,.102));
    float sweep=dab(g*vec2(.148,.472)+soot*.011);
    float nib=dab((g+vec2(.38,.57))*vec2(.434,1.39)+.012*sweep);
    float cap=codes.r-.53;
    float hue=codes.g-.5;
    float tip=codes.b-.49;
    float cone=dot(sun,normalize(vec3(p.x,p.y-4.1,p.z)+.0001));
    float blade=dot(n,sun);
    float powder=dot(leaf,vec3(.31,.56,.13));
    float hair=codes.a<.5? .66 : powder;
    float accent=1.-smoothstep(.41,.67,codes.a);
    // Closed underside, emerald trunkward bounce, cel-lit outer points.
    float fold=sin(p.y*3.07+.45*p.x+.45*p.z+.65*sin(2.07*p.x-.74*p.z)+.36*soot);
    float light=.472+.229*cone+.142*(blade-.37)+.429*cap+.121*hue+.093*fold;
    light+=.147*soot+.084*sweep+.036*nib+.077*(hair-.48);
    vec3 a,b,c,d;
    if(species==0){
        // Pinus densiflora. Bluish ink at the lower branches, warmer
        // malachite at the windward tips. Broad horizontal ledges.
        a=ink(13,51,74);
        b=ink(20,102,100);
        c=ink(52,161,117);
        d=ink(164,210,119);
        float lance=smoothstep(.19,.28,codes.a)*accent;
        light+=.046+.232*tip+.106*accent+.149*lance;
        light+=.08*smoothstep(.57,.84,hair);
    }else if(species==1){
        // Light cherry clusters: deep rose underpainting and white facets.
        a=ink(183,54,102);
        b=ink(248,105,145);
        c=ink(255,178,188);
        d=ink(255,241,222);
        light+=.074+.128*tip+.104*(hair-.5);
    }else if(species==2){
        // Preserve the vermilion and carmine rather than bleaching to orange.
        a=ink(163,26,34);
        b=ink(235,37,18);
        c=ink(255,73,28);
        d=ink(255,161,49);
        light+=.057+.143*tip+.19*accent+.084*(leaf.r-leaf.g);
    }else if(species==4){
        a=ink(185,69,18);
        b=ink(245,141,16);
        c=ink(255,201,38);
        d=ink(255,237,130);
        light+=.087+.164*tip;
    }else{
        a=ink(10,73,84);
        b=ink(31,143,89);
        c=ink(111,210,74);
        d=ink(210,240,111);
        light+=.012+.162*tip;
    }
    if(look_crown>=1){
        float grouped=sc_group(light,codes,soot,sun);
        light=grouped+(species==0?.062:species==1?.04:.0);
    }
    vec3 chroma=mix(a,b,band(light,.34,.047));
    chroma=mix(chroma,c,band(light,.655,.044));
    float flake=band(light+.09*sweep+.085*hair,.954,.043);
    chroma=mix(chroma,d,flake*(species==0?.58:.76));
    vec3 tone=mix(chroma,mix(a,c,clamp(light,0.,1.)),.167);
    if(species==1){
        float margin=codes.b;
        vec3 petals=mix(ink(217,46,98),ink(255,154,176),band(margin,.073,.043));
        petals=mix(petals,ink(255,241,222),band(margin+.072*sweep,.291,.083));
        tone=mix(tone,petals,.915*accent);
    }
    tone+=vec3(.042*(hair-.5)+.013*sweep+.009*nib);
    if(look_crown>=2 && !snow && species!=2 && species!=4){
        tone=sc_ramp(tone,light,sweep,species==0,species==1,false);
        if(look_crown>=3)tone=sc_glaze(tone,eye,sun,light,codes.b,dist,species==1);
    }
    // Bare slivers of wood retain warm umber visible through leaf openings.
    float twig=(1.-accent)*(1.-smoothstep(.035,.19,hair))*(1.-smoothstep(-.26,.11,tip));
    if(species==0)tone=mix(tone,ink(85,57,51),.48*twig);
    vec3 halfshade=species==0 ? tone*vec3(.64,.77,.94)+ink(6,9,16)
        : species==1 ? tone*vec3(.93,.795,.95)+ink(3,10,14)
        : species==2 || species==4 ? tone*vec3(.87,.75,.77)+ink(12,1,7)
        : tone*vec3(.67,.8,.93)+ink(5,9,19);
    halfshade=mix(halfshade,tone,flake*.45);
    if(snow){
        // Keep one white lid over several fans and indigo below it.
        float gather=.42*n.y+.51*cap+.485*tip+.139*cone+.096*fold+.12*soot+.078*sweep;
        float plate=1.-step(.21,codes.a);
        float mass=band((codes.a-.110)*18.+.114*nib+.10*sweep,-.046,.044);
        float snowcap=band(gather,.214,.057);
        snowcap=mix(snowcap,mass,plate*.96);
        float sky=.432+.247*blade+.21*cone+.15*sweep+.16*tip+.13*cap+.2*plate;
        vec3 rim=mix(ink(108,150,206),ink(202,225,249),band(sky,.302,.073));
        rim=mix(rim,ink(255,253,246),band(sky,.603,.049));
        float rimedge=plate*(1.-smoothstep(.105,.14,codes.a));
        rim=mix(rim,ink(151,191,231),.75*rimedge);
        vec3 evergreen=lay(ink(13,39,68),ink(21,72,95),ink(47,116,132),light);
        if(look_crown>=2){
            evergreen=sc_ramp(evergreen,light,sweep,true,false,true);
            if(look_crown>=3)rim=mix(rim,sc_glaze(rim,eye,sun,sky,codes.b,dist,true),.67);
        }
        tone=mix(evergreen,rim,snowcap)+.011*nib+.013*soot;
        halfshade=tone*vec3(.68,.785,.927)+ink(5,11,16);
        halfshade=mix(halfshade,tone,.25*snowcap);
    }
    float air=.115*smoothstep(16.,62.,dist)+.24*smoothstep(61.,158.,dist)+.44*smoothstep(148.,357.,dist);
    float lane=world_p.y+sweep*2.+7.*soot;
    float cloudbank=(1.-smoothstep(3.,16.,abs(lane-49.)))*smoothstep(85.,145.,dist);
    vec3 mist=mix(ink(55,114,165),ink(99,165,222),smoothstep(27.,105.,dist));
    mist=mix(mist,ink(213,236,249),.97*cloudbank);
    air+=cloudbank*(1.-air)*.76;
    // The snow shader already receives the scene's winter fog.
    if(snow)air=0.;
    shade_out=mix(halfshade,mist,air);
    light_out=max(tone-halfshade,vec3(0.))*(1.-air);
}
