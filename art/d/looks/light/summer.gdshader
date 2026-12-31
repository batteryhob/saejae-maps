// A clear day, as the four paintings have it. One soft wash of sky blue, pale behind the
// farthest ridge and clearer overhead, and a little thin cloud pulled out level by the wind.
// 기준서 2·3. A cloud belongs to the sky, so it has no line of its own, and none may stand as
// tall or as solid as a mountain. The strokes stay on the mountains. The snow valleys have
// the same sky, a little deeper.
// Every wisp keeps a bearing and a height on the sky sphere, so it follows the view
// direction and cannot slide with the eye.
// Godot GL Compatibility, paper = hanji.png data texture (not source_color).
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float azimuth : hint_range(-3.142,3.142) = 0.0;
uniform float elevation : hint_range(-.15,.2) = 0.0;
uniform float frost : hint_range(0.,1.) = 0.0;
uniform vec3 sunward = vec3(-.386,.734,.559); // 해가 뜬 쪽. 볕을 옮긴 맵은 그 자리로 함께 옮긴다
uniform float still : hint_range(0.,1.) = 0.0; // 한겨울(M–O). 하늘의 푸른 기를 덜어 눈밭과 한 빛으로 묶는다

float mark(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*4.0,-1.,1.);
}
float flake(vec2 cell_){
    vec3 a_ = fract(cell_.xyx*vec3(.1031,.1030,.0973));
    a_ += dot(a_,a_.yzx+33.33);
    return fract((a_.x+a_.y)*a_.z);
}
float fleece(vec2 at_){
    vec2 i_ = floor(at_);
    vec2 f_ = at_-i_;
    f_ = f_*f_*(3.-2.*f_);
    return mix(mix(flake(i_),flake(i_+vec2(1.,0.)),f_.x),
        mix(flake(i_+vec2(0.,1.)),flake(i_+vec2(1.,1.)),f_.x),f_.y);
}

// One pull of a wide dry brush. at_: bearing and height of its middle. r_: half its length
// and half its depth. tilt_: how it climbs to the right. It is loaded in the middle, breaks
// into level streaks and runs dry at both ends. Lower wisps are farther off, so finer.
void wisp(vec2 p, vec2 at_, vec2 r_, float tilt_, float tooth_, inout float white_){
    float x = mod(p.x-at_.x+PI,TAU)-PI;
    float u = x/r_.x;
    if (abs(u) < 1.) {
        float own = 17.*at_.x+53.*at_.y;
        float size = .45+1.5*at_.y;
        float z = p.y-at_.y-tilt_*x*(1.+.55*u)+.036*size*(fleece(vec2(x*6.5,own))-.5);
        float in_ = 1.-u*u-z*z/(r_.y*r_.y);
        if (in_ > 0.) {
            vec2 q = vec2(x,z)/size+own;
            float broad = fleece(q*vec2(5.9,50.));
            float pull = .50*broad+.32*fleece(q*vec2(16.,118.))+.18*fleece(q*vec2(47.,238.));
            float thick = pull+.50*in_-.71+.05*tooth_;
            float a_ = .95*smoothstep(0.,.42,thick)*smoothstep(0.,.22,in_);
            a_ = max(a_,.34*in_*broad);
            white_ = 1.-(1.-white_)*(1.-a_);
        }
    }
}

void sky(){
    vec3 d = EYEDIR;
    d.xz = mat2(vec2(cos(azimuth),sin(azimuth)),vec2(-sin(azimuth),cos(azimuth)))*d.xz;
    float y = d.y-elevation;
    // Projection of the fibres is continuous at the panorama seam and poles.
    vec2 uv = vec2(d.x+.24*d.y-.316*d.z,d.y+.22*d.z+.11*d.x);
    vec2 uv2 = vec2(.94*d.z+.23*d.x,.6*d.y-.92*d.x);
    float painted = smoothstep(.024,.34,abs(dot(d,vec3(.39,-.07,.91))));
    float bloom = mix(mark(uv2*.63),mark(uv*.63),painted);
    float drag = mix(mark(uv2*vec2(1.1,3.4)),mark(uv*vec2(1.1,3.4)),painted);
    float fibre = mix(mark(uv2*7.6),mark(uv*7.6),painted);

    // It stays pale for ten degrees above the horizon. The last range is a pale plane too
    // and has only this to stand against.
    vec3 bare = mix(vec3(.915,.963,.988),vec3(.915,.963,.992),frost);
    vec3 thin = mix(vec3(.760,.905,.985),vec3(.755,.898,.986),frost);
    vec3 full = mix(vec3(.310,.630,.935),vec3(.300,.615,.930),frost);
    vec3 deep = mix(vec3(.175,.480,.860),vec3(.160,.455,.850),frost);
    bare = mix(bare,vec3(.905,.940,.972),still);
    thin = mix(thin,vec3(.790,.885,.955),still);
    full = mix(full,vec3(.470,.680,.875),still);
    deep = mix(deep,vec3(.290,.520,.780),still);
    // The paper may stir the wash but not stain it. A clear sky has no blotches.
    float wet = y+.010*bloom+.005*drag;
    vec3 col = mix(bare,thin,smoothstep(0.,.26,wet));
    col = mix(col,full,smoothstep(.19,.52,wet));
    col = mix(col,deep,smoothstep(.52,1.05,wet));

    vec2 p = vec2(atan(d.x,-d.z),y);
    float tooth = .6*drag+.4*fibre;
    float white = 0.;
    // Overhead, broad and few.
    wisp(p,vec2(-2.55,.580),vec2(.50,.066), .06,tooth,white);
    wisp(p,vec2(-1.10,.630),vec2(.52,.070),-.05,tooth,white);
    wisp(p,vec2(  .42,.570),vec2(.46,.062), .07,tooth,white);
    wisp(p,vec2( 1.98,.610),vec2(.50,.068), .04,tooth,white);
    // At the height the walker's camera sees most. Level, with one or two on a slant.
    wisp(p,vec2(-2.94,.335),vec2(.31,.036), .05,tooth,white);
    wisp(p,vec2(-2.22,.375),vec2(.36,.042),-.06,tooth,white);
    wisp(p,vec2(-1.52,.310),vec2(.30,.031), .05,tooth,white);
    wisp(p,vec2( -.80,.385),vec2(.37,.043), .12,tooth,white);
    wisp(p,vec2( -.10,.320),vec2(.32,.035),-.04,tooth,white);
    wisp(p,vec2(  .56,.355),vec2(.30,.034), .06,tooth,white);
    wisp(p,vec2( 1.30,.345),vec2(.36,.041), .06,tooth,white);
    wisp(p,vec2( 2.16,.370),vec2(.36,.042),-.10,tooth,white);
    wisp(p,vec2( 2.80,.290),vec2(.28,.028), .04,tooth,white);
    // Torn pieces scattered over them.
    wisp(p,vec2(-2.62,.425),vec2(.24,.020), .03,tooth,white);
    wisp(p,vec2(-1.86,.430),vec2(.22,.018),-.03,tooth,white);
    wisp(p,vec2(-1.16,.415),vec2(.25,.021), .04,tooth,white);
    wisp(p,vec2( -.44,.435),vec2(.22,.018),-.02,tooth,white);
    wisp(p,vec2(  .20,.420),vec2(.24,.020), .03,tooth,white);
    wisp(p,vec2(  .90,.405),vec2(.24,.020), .04,tooth,white);
    wisp(p,vec2( 1.72,.400),vec2(.25,.021),-.03,tooth,white);
    wisp(p,vec2( 2.52,.430),vec2(.23,.019), .02,tooth,white);
    // Threads just above the crests.
    wisp(p,vec2(-2.58,.220),vec2(.21,.015), .03,tooth,white);
    wisp(p,vec2(-1.86,.240),vec2(.23,.017),-.03,tooth,white);
    wisp(p,vec2(-1.18,.210),vec2(.19,.013), .04,tooth,white);
    wisp(p,vec2( -.46,.240),vec2(.23,.017), .02,tooth,white);
    wisp(p,vec2(  .20,.215),vec2(.20,.014),-.03,tooth,white);
    wisp(p,vec2(  .96,.262),vec2(.20,.017), .05,tooth,white);
    wisp(p,vec2( 1.44,.212),vec2(.16,.012), .02,tooth,white);
    wisp(p,vec2( 1.68,.258),vec2(.24,.019),-.04,tooth,white);
    wisp(p,vec2( 2.46,.228),vec2(.22,.016), .03,tooth,white);
    wisp(p,vec2( 3.06,.208),vec2(.19,.013),-.02,tooth,white);
    col = mix(col,vec3(.990,.994,.992),white*smoothstep(.05,.16,y));

    // The sun stands where the key light of the paintings comes from, pale gold
    // with a little warm air round it.
    float disc = acos(clamp(dot(d,normalize(sunward)),-1.,1.));
    col = mix(col,vec3(1.,.940,.770),(.58-.16*frost)*exp(-9.*disc*disc));
    float seal = 1.-smoothstep(.050,.057,disc+.004*fibre);
    col = mix(col,vec3(1.,.985,.885),seal*(.95+.05*drag));

    COLOR = col+vec3(.004*fibre+.003*drag);
}
