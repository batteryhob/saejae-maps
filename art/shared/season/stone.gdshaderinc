// Treat the long diagonal already in hanji as a loaded brush. Its major
// texture axis (1, -.6) follows the length of the joint, not the camera.
// One broad impression and a shorter dry return share the same face.
vec2 jun_press(vec2 axes, float drift, float grain) {
    vec2 a = vec2(axes.x + drift*axes.y, axes.y) * vec2(.134,.049);
    vec2 ink_uv = vec2(a.y+.51*a.x, a.x-.60*a.y);
    vec2 b = vec2(axes.x + (drift-.098)*axes.y, axes.y) * vec2(.364,.121);
    vec2 edge_uv = vec2(b.y+.51*b.x, b.x-.60*b.y) + vec2(.327,.78);
    vec2 press = vec2(texture(paper,ink_uv).r,texture(paper,edge_uv).r);
    return clamp((press-vec2(.57))*3.9,-1.,1.) + vec2(.09,.19)*grain;
}

#include "res://art/shared/season/ridge.gdshaderinc"
vec3 jun_stone(vec3 source, vec3 point_ws, vec3 normal_world, float key_light,
               float grain, float exposure, float cold) {
    if(wash_rock>0){
        return chae_ridge(source,point_ws,normal_world,key_light,grain,exposure,cold);
    }
    vec2 mark;
    if (look_stone == 1) {
        mark=jun_press(vec2(dot(point_ws.xz,vec2(.82,.572)),point_ws.y),-.21,grain);
    } else {
        // Three tangent directions, softly interleaved at changes of slope.
        // On top the hand sweeps across the terrace instead of down the wall.
        vec3 w=normal_world*normal_world;
        w*=w;
        w/=max(dot(w,vec3(1.)),.0001);
        vec2 side=jun_press(point_ws.zy+vec2(4.21,.72),.16,grain);
        vec2 top=jun_press(point_ws.zx+vec2(.86,5.04),-.38,grain);
        vec2 front=jun_press(point_ws.xy,-.21,grain);
        mark=side*w.x+top*w.y+front*w.z;
    }
    // Soften the ink boundary at subpixel scale. The paper sampler uses
    // continuous derivatives on each plane before any normal blending.
    float split=.81*mark.x+.31*mark.y;
    float aa=.6*fwidth(split);
    float shadow=1.-smoothstep(-.46-aa,-.17+aa,split);
    float lift=smoothstep(.22-aa,.54+aa,split);
    float light=smoothstep(-.08,.72,key_light+.16*mark.x);
    vec3 painted=source;
    if (look_stone==3) {
        // Keep the original value grouping for foliage, AO and contact.
        // A broad light plane over a blue-black underpainting catches the
        // pale mineral return along the joint. Cold weather reduces ochre.
        float y=dot(source,vec3(.26,.62,.12));
        float facet=.51*y+.32*key_light+.14*mark.x+.085*grain;
        float width=.054+.54*fwidth(facet);
        vec3 lapis=vec3(.067,.20,.327);
        vec3 middle=vec3(.27,.44,.536);
        vec3 sunlit=mix(vec3(.895,.778,.577),vec3(.70,.82,.92),cold);
        vec3 tone=mix(lapis,middle,smoothstep(.145-width,.145+width,facet));
        tone=mix(tone,sunlit,smoothstep(.415-width,.415+width,facet));
        painted=mix(source,tone,.56*smoothstep(.045,.31,y));
    }
    vec3 dark=vec3(.033,.097,.192)+.18*painted;
    vec3 pale=mix(vec3(.266,.217,.132),vec3(.164,.209,.242),cold);
    painted=mix(painted,dark,shadow*.57);
    painted+=pale*lift*(.41+.59*light)+vec3(.033,.035,.038)*mark.y;
    return mix(source,clamp(painted,vec3(0.),vec3(1.)),exposure*(1.-.33*cold));
}
