// Display-referred colour for Godot GL Compatibility. Paint only, no displacement.
// paper = greyscale hanji.png as linear data. paths = optional R coverage mask.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from meadow.
// fog_disabled avoids applying the world's uniform fog twice over these washes.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D paths : hint_default_black, filter_linear, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool autumn=false;
uniform bool wall = false;
varying vec3 position_ws;
varying vec3 normal_ws;
varying vec3 sunlight;

// Separate colour blocks and reserved cuts on the relief surface.
float fleck(vec2 p){
    return clamp((texture(paper,p).r-.57)*3.2,-1.,1.);
}
vec3 block(vec3 low,vec3 mid,vec3 high,float key){
    return mix(mix(low,mid,smoothstep(.316,.367,key)),high,smoothstep(.67,.707,key))/255.;
}
float carved(float p,float radius){
    float aa=clamp(fwidth(p),.012,.5);
    float v=abs(fract(p)-.5);
    return (1.-smoothstep(radius-aa*.47,radius+aa*.47,v))*(1.-smoothstep(.15,.428,aa));
}
void vertex(){
    position_ws=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    normal_ws=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
    vec3 p=position_ws;
    vec3 n=normalize(normal_ws);
    float d=length(VERTEX);
    vec2 g=p.xz+.11*p.y;
    float warp=fleck(g*.026);
    float fold=fleck(g*vec2(.124,.077)+.014*warp);
    float swale=sin(.68*g.x+.38*g.y+.86*sin(.53*g.y-.33*g.x));
    float lightness=dot(n,vec3(-.386,.734,.559));
    float key=.455+.63*(lightness-.64)+.126*warp+.079*fold+.105*swale;
    vec3 jade=block(vec3(21,62,69),vec3(48,130,90),vec3(160,177,76),key);
    if(autumn)jade=block(vec3(40,84,72),vec3(157,146,52),vec3(226,168,50),key);
    vec3 gold=block(vec3(184,103,43),vec3(233,169,72),vec3(250,214,139),key+.146);
    float track=0.;
    if(path_bounds.z>0. && path_bounds.w>0. && !wall){
        vec2 st=(p.xz-path_bounds.xy)/path_bounds.zw;
        vec2 edge=min(st,1.-st);
        float mask=texture(paths,st).r+.049*warp+.058*fold;
        track=smoothstep(.604,.68,mask)*step(0.,min(edge.x,edge.y))*smoothstep(.53,.71,n.y);
    }
    float ledge=wall && p.y>119. && p.y<124. && p.z< -144. && p.z> -161. && abs(p.x-4.)<16.? smoothstep(.72,.93,n.y):0.;
    if(ledge>.0)track=1.-smoothstep(.71,.95,abs(p.x-3.85+.80*sin((p.z+152.)*.72))+.15*fold);
    vec3 field=mix(jade,gold,track);
    // Fine, tapered whittling along the path follows the land, never the screen.
    float grass=carved(3.2*g.x+4.4*g.y+.6*swale,.093);
    float against=carved(3.3*g.x-1.6*g.y+.56*swale,.06);
    float channel=smoothstep(.42,.77,fold+.29*swale);
    field=mix(field,vec3(1.,.904,.649),channel*grass*.70);
    field=mix(field,vec3(.11,.18,.19),against*.38*(1.-smoothstep(-.65,-.3,warp+.55*fold)));
    vec2 cliff=vec2(p.x-.71*p.z,p.y+.13*p.z);
    float strata=fleck(cliff*vec2(.015,.009));
    float veins=fleck(cliff*vec2(.043,.024)+.049*strata);
    float mass=.285+.501*lightness+.13*strata+.051*veins;
    vec3 rock=block(vec3(23,41,70),vec3(35,90,104),vec3(85,148,133),mass);
    vec3 moss=block(vec3(14,61,72),vec3(25,112,91),vec3(125,170,112),mass+.038);
    rock=mix(rock,moss,smoothstep(.44,.55,n.y+.12*strata+.05*veins));
    float line=cliff.x*1.03+cliff.y*.62+1.24*sin(.2*cliff.y+.19*cliff.x)+.26*veins;
    float groove=carved(line,.112);
    float hatch=carved(cliff.y*1.17-.46*cliff.x+.16*veins,.071);
    float lip=smoothstep(.22,.39,veins+.3*strata);
    rock=mix(rock,vec3(.80,.849,.655),.52*groove*lip);
    rock=mix(rock,vec3(.072,.11,.21),.55*hatch*(1.-smoothstep(-.39,.18,mass+.36*veins)));
    float lawn=wall?ledge:smoothstep(.72,.803,n.y+.05*fold+.069*warp)*COLOR.a;
    vec3 col=mix(rock,field,lawn)*(.856+.144*COLOR.r);
    // Cream banks cut between successive blue-green ridges.
    float alt=p.y+3.9*sin(.068*p.x+.018*p.z)+1.55*strata;
    float bank=1.-smoothstep(2.6,4.35,min(abs(alt-46.),abs(alt-94.)));
    float mist=.16*smoothstep(14.,42.,d)+.27*smoothstep(53.,126.,d)+.32*smoothstep(130.,342.,d);
    vec3 distance_ink=mix(vec3(.357,.60,.635),vec3(.784,.838,.718),smoothstep(126.,365.,d));
    col=mix(col,distance_ink,mist);
    col=mix(col,vec3(.947,.882,.681),bank*.57*smoothstep(68.,141.,d));
    vec3 shade=mix(col,vec3(.058,.136,.208),.395*(1.-smoothstep(8.,45.,d)));
    ALBEDO=vec3(1.);
    EMISSION=shade;
    sunlight=max(col-shade,vec3(0.));
}
void light(){
    DIFFUSE_LIGHT+=sunlight*.455*smoothstep(.42,.59,ATTENUATION);
}
