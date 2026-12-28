float wash(vec2 uv){return clamp((texture(paper,uv).r-.57)*4.1,-1.,1.);}
// Curving white collars where the upper runnel meets exposed bars.
float runnel_wake(vec2 p,float width,float tick,float tooth){
    vec2 g=p/width;
    float turn=length(vec2(g.x,.67*g.y))+.18*tooth;
    float rim=(1.-smoothstep(.05,.181,abs(turn-.955)))*(1.-smoothstep(.39,1.26,g.y));
    float sweep=abs(g.x)-1.-.183*g.y+.18*sin(1.71*g.y-tick*4.6)+.12*tooth;
    float taper=smoothstep(.04,.44,g.y)*(1.-smoothstep(.78,2.77,g.y));
    float wake=(1.-smoothstep(.014,.148,abs(sweep)))*taper;
    return max(wake,rim);
}

vec3 yeoul_runnel(vec3 wp,float a,float t,float clock){
    float edge=abs(a-.5)*2.;
    float fringe=smoothstep(.43,1.,edge);
    float spill=t-.165*clock;
    vec3 col;
    // A broad jade glint between two veins of shallower reflected sky.
    // On the horizontal apron, strokes use metres rather than tapering UV.
    float u=dot(wp.xz-vec2(-44.,-140.),vec2(.94174191,-.336336397));
    vec2 st=vec2(u,spill*13.4);
    float rough=wash(st*vec2(.12,.059));
    float pressure=wash(st*vec2(.28,.183)+rough*.014);
    float twist=wash(st*vec2(.62,.19)+pressure*.011);
    float fibre=wash(st*vec2(.92,.44)+rough*.004);
    float band=.51*rough+.27*pressure+.15*twist+.07*fibre;
    float arcsign=cos(u*4.68+.72*pressure+twist*.18+t*7.);
    band+=.163*arcsign;
    float sky=clamp(.309+.537*band+.372*smoothstep(-.26,.109,t)+fringe*.23*(1.-smoothstep(-.18,-.015,t)),0.,1.);
    vec3 deep=winter?vec3(.417,.676,.845):vec3(.026,.346,.464);
    vec3 glass=winter?vec3(.604,.839,.974):vec3(.105,.595,.653);
    vec3 jade=winter?vec3(.745,.907,.995):vec3(.292,.799,.785);
    col=mix(deep,glass,smoothstep(.18,.48,sky));
    col=mix(col,jade,smoothstep(.50,.73,sky));
    col=mix(col,vec3(.667,.925,.952),.84*smoothstep(.69,.78,sky));
    float rim=smoothstep(.727,.825,edge+.036*rough+.047*pressure+.053*twist)*(1.-smoothstep(-.19,-.02,t));
    float arcs=sin(102.*spill+1.6*pressure+.33*rough+u*.88)+.38*sin(14.*u+twist*1.3);
    float wake=smoothstep(1.21,1.33,arcs+.28*twist)*smoothstep(.06,.32,band+.15);
    float lace=smoothstep(.46,.79,band+.32*fibre+.18*twist);
    col=mix(col,vec3(.959,1.,.992),max(max(lace,wake),rim*.82));
    if(t<-.021){
        float v=dot(wp.xz-vec2(-44.,-140.),vec2(.336336397,.94174191));
        vec2 p=vec2(u,v);
        float wake1=runnel_wake(p-vec2(18.23,-4.1),.341,clock,twist);
        float wake2=runnel_wake(p-vec2(16.56,-8.99),.427,clock,pressure);
        float wake3=runnel_wake(p-vec2(18.79,-7.22),.78,clock,twist);
        float neck=max(wake1,max(wake2,wake3));
        col=mix(col,vec3(.895,.99,.986),neck*(winter?.38:.93));
    }
    col+=.047*twist+.019*fibre;
    return col;
}
