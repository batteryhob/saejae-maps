// Trunks. A wash for the round form, one vocabulary of marks for each species,
// and a brush line on the turning edge. Needs sansu.gdshaderinc before it.
//
// uv_: x once round the limb, y along it. age_: 0 twig, 1 old trunk. lobe_:
// the swelling of the stem. key_: light. height_: metres above the root.
// kind_: 0 red pine, 1 cherry, 2 oak family, 3 birch.
// The plates of an old red pine. Longer than wide, no two alike, never fully
// outlined. x: distance to the crack. y: a shade of its own. z: how far the
// point lies below the middle of its plate. round_: plates round the trunk.
vec3 ss_plate(vec2 at_,float round_){
    vec2 id_=floor(at_);
    vec2 in_=at_-id_;
    float a_=9.;
    float b_=9.;
    float own_=.5;
    float fall_=0.;
    for(int j_=-1;j_<=1;j_++){
        for(int i_=-1;i_<=1;i_++){
            vec2 n_=vec2(float(i_),float(j_));
            vec2 c_=id_+n_;
            vec2 h_=ss_hash(vec2(mod(c_.x,round_),c_.y)+vec2(3.,57.));
            vec2 o_=n_+vec2(.5)+.86*(h_-.5)-in_;
            float d_=length(o_);
            if(d_<a_){
                b_=a_;
                a_=d_;
                own_=h_.y;
                fall_=o_.y;
            }else if(d_<b_){
                b_=d_;
            }
        }
    }
    return vec3(b_-a_,own_,fall_);
}
vec3 ss_bark(vec2 uv_,float age_,float lobe_,float key_,float height_,float metres_,float grain_,int kind_){
    float brush_=ss_near_gain(SS_BARK_STROKE,metres_);
    float v_=.47+.40*key_+.12*lobe_+.11*grain_*brush_;
    vec3 c_=vec3(.5);
    float mark_=0.;
    if(kind_==0){
        // Charcoal plates at the foot, cinnabar and ochre where the bark is young.
        float red_=smoothstep(.7,3.8,height_+.6*grain_);
        vec2 g_=vec2(uv_.x*7.,uv_.y*2.7);
        g_.x+=.22*sin(uv_.y*7.3+1.7)+.11*grain_;
        float w_=length(fwidth(g_));
        vec3 p_=ss_plate(g_,7.);
        float seen_=smoothstep(.10,.42,age_)*(1.-smoothstep(.22,.58,w_))*mix(1.,.26,red_);
        // Two dry pulls along the limb. They break the cracks and leave paper.
        float dry_=clamp((texture(paper,uv_*vec2(2.,.19)+vec2(.13,.41)).r-.57)*4.2,-1.,1.);
        float tooth_=clamp((texture(paper,uv_*vec2(3.,1.10)+vec2(.61,.07)).r-.57)*3.9,-1.,1.);
        v_+=(.26*(p_.y-.5)-.07)*seen_+.13*dry_*age_*brush_;
        float lo_=smoothstep(.22,.40,v_);
        float hi_=smoothstep(.60,.76,v_);
        vec3 a_=mix(vec3(.225,.150,.175),vec3(.385,.165,.130),red_);
        vec3 b_=mix(vec3(.510,.350,.265),vec3(.735,.385,.205),red_);
        vec3 d_=mix(vec3(.835,.670,.475),vec3(.975,.670,.370),red_);
        c_=mix(mix(a_,b_,lo_),d_,hi_);
        // Ink gathers under the lower lip of a plate and dies out up its sides.
        // Where the hand ran dry two plates are left joined.
        float lip_=smoothstep(-.30,.42,p_.z);
        float wide_=max(.010+.14*lip_+.060*tooth_,0.);
        mark_=(1.-smoothstep(wide_,wide_+.07+.6*w_,p_.x))*smoothstep(-.26,.34,tooth_+.70*dry_+.95*lip_-.66);
        mark_*=seen_;
        // A few long furrows run on through all of it.
        mark_=max(mark_,.62*smoothstep(.30,.72,-dry_)*smoothstep(.10,.42,age_)*(1.-smoothstep(24.,60.,metres_))*mix(1.,.45,red_));
        return mix(c_,vec3(.120,.085,.140),min(1.,.74*mark_*brush_));
    }
    float lo_=smoothstep(.22,.40,v_);
    float hi_=smoothstep(.60,.76,v_);
    if(kind_==1){
        // Plum brown, with the short level pores of an old cherry.
        c_=mix(mix(vec3(.235,.155,.215),vec3(.500,.365,.360),lo_),vec3(.815,.670,.550),hi_);
        vec2 g_=vec2(uv_.x*4.,uv_.y*11.);
        float w_=length(fwidth(g_));
        vec2 h_=ss_hash(floor(g_));
        vec2 f_=fract(g_)-.5;
        f_.x+=.35*(h_.x-.5);
        mark_=(1.-smoothstep(.07,.16+.3*w_,abs(f_.y)))*(1.-smoothstep(.20,.33,abs(f_.x)))*step(.42,h_.y);
        mark_*=smoothstep(.08,.36,age_)*(1.-smoothstep(.22,.55,w_));
    }else if(kind_==2){
        // Warm brown, long dry furrows.
        c_=mix(mix(vec3(.195,.160,.205),vec3(.490,.400,.315),lo_),vec3(.840,.725,.520),hi_);
        float f_=(texture(paper,uv_*vec2(3.,.21)+.012*grain_).r-.57)*3.9;
        mark_=smoothstep(.14,.56,-f_)*smoothstep(.08,.40,age_)*(1.-smoothstep(28.,70.,metres_));
    }else{
        // White bark, blue on the shaded side. The dark only sits in the scars.
        c_=mix(mix(vec3(.370,.500,.640),vec3(.765,.820,.860),lo_),vec3(.995,.970,.895),hi_);
        vec2 g_=vec2(uv_.x*3.,uv_.y*5.);
        float w_=length(fwidth(g_));
        vec2 h_=ss_hash(floor(g_));
        vec2 f_=fract(g_)-.5;
        f_.x+=.4*(h_.x-.5);
        f_.y+=.5*f_.x*f_.x;
        mark_=(1.-smoothstep(.05,.13+.3*w_,abs(f_.y)))*(1.-smoothstep(.16,.36,abs(f_.x)))*step(.40,h_.y);
        mark_*=smoothstep(.06,.28,age_)*(1.-smoothstep(.22,.55,w_));
    }
    return mix(c_,vec3(.115,.105,.160),min(1.,.74*mark_*brush_));
}
