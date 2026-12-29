// Crowns are written, not cut out. Every species has one mark of the dot
// vocabulary: fans of needles for the pine, five petals for the cherry, the
// three-stroke gae dot for oak, round dots for zelkova, rice dots for hornbeam.
// A card far away carries the same few marks as a card close by, so a distant
// tree is painted with fewer, larger touches. Needs sansu.gdshaderinc first.
//
// card_: x -1..1 across, y 0 at the twig to about 2 at the tip.
// px_: one screen pixel in card units.

// 0 deep, 1 lit. One normal per crown keeps the light in whole planes.
float ss_crown_light(vec3 mass_,vec4 codes_,float wash_){
    return clamp(.46+.34*dot(mass_,SS_SUN)+.36*(codes_.r-.48)+.10*(codes_.b-.45)+.07*wash_,0.,1.);
}
vec3 ss_ramp(vec3 a_,vec3 b_,vec3 c_,vec3 d_,float v_,float soft_){
    vec3 m_=mix(a_,b_,smoothstep(.29-soft_,.34+soft_,v_));
    m_=mix(m_,c_,smoothstep(.55-soft_,.60+soft_,v_));
    return mix(m_,d_,smoothstep(.79-soft_,.85+soft_,v_));
}

// ---- pine -----------------------------------------------------------------
// One fan: x how far inside (card units), y 0 root to 1 tip, z 1 between needles.
// Needles are strokes of one width. They touch at the twig and part at the tip.
vec4 ss_tuft(vec2 card_,vec2 root_,float r_,float turn_,float px_){
    vec2 v_=(card_-root_)/r_;
    float len_=length(v_);
    float ang_=atan(v_.x,v_.y+.00001)+turn_;
    float k_=ang_*6.4+root_.x*7.+19.;
    float gap_=abs(fract(k_)-.5)*2.;
    float edge_=1.-.32*gap_-.17*fract(sin(floor(k_)*12.9898+root_.y*78.233)*437.5853);
    float in_=min(edge_-len_,(1.72-abs(ang_))*max(len_,.25))*r_;
    float slit_=smoothstep(.024,.044+1.1*px_/r_,gap_*.078*len_);
    return vec4(in_+.45*px_,len_,slit_,0.);
}
// Whole wheels of needles over the solid pads that back the fans.
// 0 the ink underneath, 1 a needle in the light.
float ss_wheels(vec2 at_,float px_){
    float v_=0.;
    for(int i_=0;i_<3;i_++){
        float f_=float(i_);
        vec2 p_=at_*(1.+.13*f_)+vec2(.37,.71)*f_;
        vec2 h_=ss_hash(floor(p_)+19.*f_);
        vec2 o_=fract(p_)-.5-.14*(h_-.5);
        float l_=length(o_)/.43;
        float k_=(atan(o_.x,o_.y+.00001)*.1591549+h_.x)*19.;
        float side_=abs(fract(k_)-.5)*.3307*l_;
        float tip_=1.-.26*fract(sin(floor(k_)*12.9898+h_.y*78.233)*437.5853);
        float on_=(1.-smoothstep(.034,.052+2.3*px_,side_))*(1.-smoothstep(tip_-.06,tip_,l_));
        v_=mix(v_,.50+.50*h_.y,on_);
    }
    return mix(v_,.40,smoothstep(.06,.22,px_));
}
void ss_over(inout vec4 top_,inout float pool_,inout float in_,vec4 fan_){
    in_=max(in_,fan_.x);
    if(fan_.x>0.){
        top_=fan_;
        pool_=0.;
    }else{
        pool_=max(pool_,1.-smoothstep(0.,.13,-fan_.x));
    }
}
// Six fans, the lower ones in front. Ink pools behind each front edge.
void ss_needles(vec2 card_,float px_,float seed_,out float in_,out float reach_,out float gap_,out float pool_,out float twig_){
    vec4 top_=vec4(-1.,.5,0.,0.);
    float s_=.16*(seed_-.5);
    in_=-1.;
    pool_=0.;
    ss_over(top_,pool_,in_,ss_tuft(card_,vec2(.02-s_,1.31),.46,s_,px_));
    ss_over(top_,pool_,in_,ss_tuft(card_,vec2(-.41,1.00+s_),.44,.20,px_));
    ss_over(top_,pool_,in_,ss_tuft(card_,vec2(.40,1.06),.44,-.20,px_));
    ss_over(top_,pool_,in_,ss_tuft(card_,vec2(.02,.70-s_),.50,0.,px_));
    ss_over(top_,pool_,in_,ss_tuft(card_,vec2(-.49,.42),.45,.32,px_));
    ss_over(top_,pool_,in_,ss_tuft(card_,vec2(.49,.47+s_),.47,-.30,px_));
    reach_=top_.y;
    gap_=top_.z;
    twig_=min(.017+.25*px_-abs(card_.x-.03*sin(4.*card_.y+6.*seed_)),1.2-card_.y);
}

// ---- broadleaf ------------------------------------------------------------
float ss_drop(vec2 o_,vec2 dir_,float long_,float wide_){
    float t_=clamp(dot(o_,dir_)/long_,0.,1.);
    return wide_*(.35+1.30*t_)*(1.-.5*t_*t_)-length(o_-dir_*(long_*t_));
}
float ss_glyph(vec2 o_,float r_,float spin_,int kind_){
    if(kind_==1){
        float a_=atan(o_.x,o_.y+.00001)+6.2832*spin_;
        return r_*(.92+.20*cos(5.*a_))-length(o_);
    }
    if(kind_==2){
        vec2 q_=o_-vec2(.24*(spin_-.5),.18);
        float m_=ss_drop(q_,vec2(0.,-1.),1.25*r_,.36*r_);
        m_=max(m_,ss_drop(q_,vec2(-.76,-.65),1.30*r_,.36*r_));
        return max(m_,ss_drop(q_,vec2(.76,-.65),1.30*r_,.36*r_));
    }
    if(kind_==3)return 1.04*r_-length(o_*vec2(1.,1.12));
    return r_-length(vec2(1.75*o_.x+.45*(spin_-.5)*o_.y,.86*o_.y));
}
// Turn broadleaf dabs into bent, pointed leaves where the card resolves them.
// The cell seed fixes the lean and fold through camera motion and gusts.
float ss_leaf(vec2 o_,float r_,vec2 h_,bool broad_,out float fold_){
    float lean_=2.1*(fract(h_.x+.61*h_.y)-.5);
    vec2 axis_=normalize(vec2(lean_,1.));
    float t_=clamp(dot(o_,axis_)/max(1.16*r_,.001),-1.5,1.5);
    float x_=dot(o_,vec2(axis_.y,-axis_.x))+.37*r_*(h_.x-.5)*(t_*t_-.36);
    float w_=(broad_?.96:.67)*r_;
    fold_=.04*t_+.047*clamp(4.*x_/max(w_,.001),-1.,1.);
    return w_*(1.-t_*t_)*(1.-.24*t_)-abs(x_);
}
// Three passes over the same cluster: the dark first, the young leaves last.
// kind_: 1 petals, 2 gae, 3 round, 4 rice. per_: marks along one card unit.
void ss_dabs(vec2 card_,float px_,float per_,float seed_,int kind_,out float in_,out float tone_,out float heart_,out float twig_){
    in_=-1.;
    tone_=0.;
    heart_=1.;
    for(int i_=0;i_<3;i_++){
        float f_=float(i_);
        float s_=per_*(1.+.19*f_);
        vec2 off_=vec2(3.17,7.31)*f_+vec2(13.,5.)*seed_;
        vec2 at_=card_*s_+off_;
        vec2 id_=floor(at_);
        vec2 h_=ss_hash(id_+17.*f_);
        // The whole mark belongs to the cluster or it does not. Never a cut dot.
        vec2 mid_=(id_+.5-off_)/s_;
        float rim_=length((mid_-vec2(0.,1.02))/vec2(.97,.94));
        float on_=(1.-smoothstep(.70,1.02,rim_))*step(h_.x*.55,1.12-rim_);
        vec2 o_=fract(at_)-.5-.24*(h_-.5);
        float r_=(.30+.08*h_.y)*on_;
        float mark_=ss_glyph(o_,r_,h_.x,kind_);
        float fold_=0.;
        // Blend back to the original rice and round marks below four pixels.
        if(kind_>=3 && px_*s_<.18){
            float detail_=1.-smoothstep(.055,.18,px_*s_);
            float leaf_=ss_leaf(o_,r_,h_,kind_==3,fold_);
            mark_=mix(mark_,leaf_,detail_);
            fold_*=detail_;
        }
        float m_=mark_/s_+.5*px_*on_;
        if(on_<.02)m_=-1.;
        if(m_>0.){
            tone_=(h_.y-.5)*.24+(f_-1.)*.11+fold_;
            heart_=length(o_)/max(r_,.001);
        }
        in_=max(in_,m_);
    }
    twig_=min(.015+.25*px_-abs(card_.x-.04*sin(3.7*card_.y+6.*seed_)),1.5-card_.y);
}
