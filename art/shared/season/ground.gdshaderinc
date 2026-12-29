const int wash_light = 1;
// Material-level negative controls for identical-camera review.
uniform bool chae_verge_enabled=true;
uniform bool chae_exposure_enabled=true;

// Same interrupted cast and tighter blue-black foot on both host types.
// The light pass extracts the equivalent local block from D's archive.
vec3 chae_shadow(vec3 col,float shadow,float root,float stroke,float tooth){
    float under=smoothstep(.24,.45,shadow+.22*stroke+.16*tooth)*smoothstep(.15,.64,shadow);
    float contact=clamp(.48*root+.20*smoothstep(.14,.64,root+.105*tooth),.0,.76);
    vec3 cool=col*vec3(.56,.72,.86)+vec3(.016,.039,.096);
    col=mix(col,cool,under*.88);
    col=mix(col,col*vec3(.38,.57,.71)+vec3(.0,.021,.044),contact);
    return col;
}

// Separate the broad stain across the ground from fine flecks along
// the tread. Preserve the original path, water and contact masks.
vec3 chae_bank(vec3 base,vec3 p,float sun,float slope,float road,
               float frost,float thaw_level,float aspect_id,float exposure){
    vec2 axis=p.xz+vec2(-.21,.17)*p.y;
    float bank=(texture(paper,axis*.031,3.45).r-.57)*4.41;
    float tuft=(texture(paper,axis*vec2(.097,.066)+.014*bank,2.1).r-.57)*3.82;
    float rise=sun+.35*bank+.13*tuft;
    float fade=.054+min(.112,.52*fwidth(rise));
    float key=smoothstep(.595-fade,.595+fade,rise);
    float bright=smoothstep(.888-fade,.888+fade,rise);
    vec3 shade=mix(vec3(.052,.401,.335),vec3(.161,.446,.238),max(.0,aspect_id));
    vec3 young=mix(vec3(.171,.696,.382),vec3(.392,.737,.242),max(.0,aspect_id));
    vec3 fresh=mix(vec3(.503,.872,.341),vec3(.792,.896,.288),max(.0,aspect_id));
    vec3 leaf=mix(mix(shade,young,key),fresh,bright);
    vec3 ochre=mix(mix(vec3(.345,.273,.245),vec3(.688,.49,.302),key),
                   vec3(.802,.627,.396),bright);
    float dry=smoothstep(.03,.575,thaw_level-.214*bank+.095*tuft);
    leaf=mix(leaf,mix(vec3(.332,.365,.277),vec3(.81,.698,.394),.48*key+.52*bright),dry);
    vec3 roadbed=mix(leaf,ochre,road)+.036*tuft;
    vec3 snowfield=mix(vec3(.435,.633,.882),vec3(.73,.827,.942),key);
    snowfield=mix(snowfield,vec3(.931,.969,.999),bright);
    vec3 enamel=mix(roadbed,snowfield,frost);
    float amount=wash_light==2?.59:.378;
    return mix(base,enamel*exposure,amount*max(slope,road)*(1.-.48*road));
}

// Single channel of soft footprints, rasterized from the fitted poses
// after clearance. Do not project onto walls, the sky, or open water.
uniform sampler2D root_mask : hint_default_black,filter_linear_mipmap,repeat_disable;
vec3 chae_contact(vec3 base, vec2 uv, float gate) {
    vec2 inside=min(uv,1.-uv);
    float nest=texture(root_mask,uv).r*step(0.,min(inside.x,inside.y));
    vec3 shade=base*vec3(.36,.55,.72)+vec3(.012,.024,.044);
    return mix(base,shade,min(1.,nest*gate*(wash_light==1?.92:1.28)));
}
