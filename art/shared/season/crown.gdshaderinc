const int wash_crown = 2;
// Tree-space strokes and lighting only. Normal and hue are evaluated on the
// unbent rest mesh so wind, camera motion and LOD changes do not reseed them.
varying vec4 sc_volume;

// Approximate the deciduous dome or layered shelves of a red pine. An
// asymmetric contour pulls neighbouring fans into one plane of sunlight.
vec4 sc_envelope(vec3 pos, mat3 normal_to_world, vec2 root_xz, bool pine){
    float angle=dot(pos.xz,vec2(.72,-.55));
    float lobe=sin(2.84*pos.y+.45*angle+.61*sin(1.74*angle));
    vec3 bulge=vec3(pos.x,pos.y-(pine?4.56:4.08),pos.z);
    bulge.y=bulge.y*(pine?.62:.87)+.68+(pine?1.09:.69)*lobe;
    vec3 mass=normalize(normal_to_world*(bulge+vec3(.001)));
    float seed=.72*sin(dot(root_xz,vec2(.697,.236)))+.28*cos(dot(root_xz,vec2(-.26,.581)));
    if(wash_crown>0){
        // Compress pine light into stepped horizontal shelves. Vary their
        // height per trunk and tip each shelf upward towards one shoulder.
        // Deciduous trees have broader, nearly round lobes.
        float arc=pos.y+(pine?.095:.21)*angle;
        float ledge=sin(arc*(pine?3.63:2.38)+seed*2.7+.61*sin(angle*1.83+seed));
        bulge.y=(pos.y-(pine?4.56:4.08))*(pine?.41:.78)+.47+(pine?1.54:.81)*ledge;
        bulge.xz+=vec2(.31,-.18)*ledge;
        mass=normalize(normal_to_world*(bulge+vec3(.001)));
    }
    return vec4(mass,seed);
}

// Re-illuminate a group with one normal. Preserve part of the fan light and
// the coarsest paper wash, reducing isolated dark and light specks.
float sc_group(float previous, vec4 codes, float wash, vec3 axis){
    vec3 normal=normalize(sc_volume.xyz+vec3(.0001));
    float cap=.429+.315*dot(normal,axis)+.315*(codes.r-.48);
    cap+=.115*(codes.b-.45)+.062*wash;
    if(wash_crown>0){
        // Pull the spray cards towards a common value. Retain the encoded
        // outer tips, leaving a few broken strokes on the sunlit edges.
        float plane=.418+.333*dot(normal,axis)+.242*(codes.r-.48);
        plane+=.13*(codes.b-.45)+.054*wash;
        return mix(previous,plane,wash_crown==1?.79:.87);
    }
    return mix(previous,cap,.64);
}

// Shadows cool towards indigo. Light moves to jade, then young yellow shoots.
// Blossom tips stay warm while the recesses retain the pink underpainting.
vec3 sc_ramp(vec3 paint, float value, float stroke, bool pine, bool blossom, bool frost){
    float seed=sc_volume.w;
    float level=value+.073*seed+.041*stroke;
    vec3 low=vec3(.027,.217,.289);
    vec3 mid=vec3(.036,.559,.376);
    vec3 high=vec3(.565,.848,.245);
    vec3 tip=vec3(.934,.963,.484);
    if(pine){
        low=vec3(.036,.156,.257);
        mid=vec3(.031,.379,.358);
        high=vec3(.102,.675,.459);
        tip=vec3(.681,.884,.367);
    }
    if(frost){
        low=vec3(.041,.15,.273);
        mid=vec3(.048,.321,.396);
        high=vec3(.116,.515,.568);
        tip=vec3(.397,.679,.744);
    }
    if(blossom){
        low=vec3(.586,.106,.346);
        mid=vec3(.967,.273,.475);
        high=vec3(1.,.616,.667);
        tip=vec3(1.,.942,.872);
    }
    if(wash_crown>0){
        // One malachite mass, one plane of young shoots and sparse yellow
        // rims. Keep cherry tips warm, over a cooler rose underpainting.
        bool bold=wash_crown==2;
        if(blossom){
            low=vec3(.607,.112,.306);
            mid=vec3(.960,.304,.471);
            high=vec3(1.,.658,.702);
            tip=vec3(1.,.938,.829);
        }else if(frost){
            low=vec3(.049,.176,.315);
            mid=vec3(.059,.343,.412);
            high=vec3(.152,.575,.564);
            tip=vec3(.475,.741,.741);
        }else if(pine){
            low=vec3(.050,.203,.287);
            mid=vec3(.047,.368,.362);
            high=vec3(.151,.632,.443);
            tip=vec3(.599,.839,.467);
        }else{
            low=vec3(.037,.271,.306);
            mid=vec3(.052,.541,.370);
            high=vec3(.288,.771,.332);
            tip=vec3(.803,.912,.382);
        }
        // Filter according to how much the rest normal changes per pixel.
        // At long range the paper streaks recede before the larger lobes.
        float footprint=length(fwidth(sc_volume.xyz));
        float small=smoothstep(.020,.119,footprint);
        float w=(bold?.031:.053)+.069*small;
        float key=value+.046*seed+.046*stroke*(1.-small);
        float cut=blossom?.538:(pine?.557:.585);
        vec3 pool=mix(low,mid,smoothstep(.291-w,.291+w,key));
        pool=mix(pool,high,smoothstep(cut-w,cut+w,key));
        float rim=blossom?.747:(pine?.815:.789);
        pool=mix(pool,tip,smoothstep(rim-w,rim+w,key));
        vec3 tint=blossom?vec3(.0,.052,.044):vec3(.068,.023,-.041);
        pool+=tint*seed*clamp(key+.15,0.,1.);
        // A little of the species' original paint preserves the tiny
        // blossom petals and the distinction between willow and oak.
        float coverage=blossom?(bold?.80:.62):(bold?.925:.814);
        return mix(paint,pool,coverage);
    }
    vec3 dye=mix(low,mid,smoothstep(.233,.341,level));
    dye=mix(dye,high,smoothstep(.541,.634,level));
    dye=mix(dye,tip,smoothstep(.805,.889,level));
    float warmth=clamp(level+.22,0.,1.)*seed;
    dye+=warmth*(blossom?vec3(.0,.062,.015):vec3(.068,.023,-.056));
    return mix(paint,dye,blossom?.46:.68);
}

// The two-sided paper leaves brighten most when looking towards the sun.
// Shape this around the outer envelope instead of outlining cutout cards.
vec3 sc_glaze(vec3 paint, vec3 eye, vec3 axis, float value, float tip, float dist, bool blossom){
    vec3 normal=normalize(sc_volume.xyz+vec3(.0001));
    float edge=1.-smoothstep(.06,.53,abs(dot(eye,normal)));
    float facing=smoothstep(.05,.81,dot(normal,axis));
    float through=smoothstep(.19,.89,dot(-eye,axis));
    float light=(.44*edge*facing+.36*through)*smoothstep(.25,.72,value);
    light*=(.24+.76*clamp(tip,0.,1.))*(1.-smoothstep(24.,85.,dist));
    return mix(paint,blossom?vec3(1.,.978,.846):vec3(.964,1.,.534),light);
}
