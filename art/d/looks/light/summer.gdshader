// 맑은 하늘의 바림은 능선 너머에서 가장 옅다. 산과 같은 한지에 구름을 올리되 구름에는 먹선을 두르지 않는다.
// 겨울은 frost.gd에서 이 하늘에 눈구름을 덧칠한다. paper는 hanji.png의 선형 데이터다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float azimuth : hint_range(-3.142,3.142) = 0.0;
uniform float elevation : hint_range(-.15,.2) = 0.0;
uniform float frost : hint_range(0.,1.) = 0.0;
uniform vec3 sunward = vec3(-.386,.734,.559); // 해가 뜬 쪽. 볕을 옮긴 맵은 그 자리로 함께 옮긴다
uniform float still : hint_range(0.,1.) = 0.0; // 한겨울(M–O). 하늘의 푸른 기를 덜어 눈밭과 한 빛으로 묶는다

#include "res://art/shared/season/cloud_brush.gdshaderinc"

void sky(){
    vec3 d = EYEDIR;
    d.xz = mat2(vec2(cos(azimuth),sin(azimuth)),vec2(-sin(azimuth),cos(azimuth)))*d.xz;
    float y = d.y-elevation;
    float bearing=atan(d.x,-d.z);
    vec3 hand=cloud_fibre(d,bearing);
    float bloom=hand.x;
    float drag=hand.y;
    float fibre=hand.z;
    // 가장 낮은 획이 산마루에 흰 테두리처럼 이어지지 않게 띄우고 붓끝을 끊는다.
    vec2 sweep=cloud_scroll(vec2(bearing,y-.028),hand);
    float dry=smoothstep(.21,.41,y+.078*drag+.041*fibre);
    sweep.x*=mix(.48,1.,dry);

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

    // 밝은 하늘을 남겨 두고 붓이 닿은 자리만 두 번 올린다.
    col+=vec3(.043,.029,.012)*(.72*bloom+.50*drag+.19*fibre)*smoothstep(.055,.34,y);
    vec3 bank=mix(vec3(.701,.839,.931),vec3(1.,.992,.957),smoothstep(.04,.67,sweep.y+.27*bloom));
    col=mix(col,bank,sweep.x);

    // The sun stands where the key light of the paintings comes from, pale gold
    // with a little warm air round it.
    float disc = acos(clamp(dot(d,normalize(sunward)),-1.,1.));
    col = mix(col,vec3(1.,.940,.770),(.58-.16*frost)*exp(-9.*disc*disc));
    float seal = 1.-smoothstep(.050,.057,disc+.004*fibre);
    col = mix(col,vec3(1.,.985,.885),seal*(.95+.05*drag));

    COLOR = col+vec3(.004*fibre+.003*drag);
}
