// 장마의 하늘. 물안개골에서는 구름 너머로 해가 비친다. 얇게 덮인 흐린 날에서 부슬비를 지나 층층이 낮게 깔린 폭우의 먹구름까지
// weather 하나로 이어진다. 구름은 먹을 겹쳐 바른 붓자국이고 방위와 높이에 묶여 있어 시점을 돌려도 미끄러지지 않는다.
// 능선에 닿는 띠는 먼 산이 녹는 빛(mon_low)과 같은 값이다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float elevation : hint_range(-.15,.2) = 0.0;
#include "res://art/shared/season/monsoon/air.gdshaderinc"
#include "res://art/shared/season/cloud_brush.gdshaderinc"

float mark(vec2 at_){
    return clamp((textureLod(paper,at_,1.).r-.57)*4.,-1.,1.);
}
float bank(vec2 at_){
    return .52*mon_noise(at_)+.28*mon_noise(at_*2.07+vec2(3.7,1.9))+.20*mon_noise(at_*4.31+vec2(8.1,5.3));
}

void sky(){
    vec3 d=EYEDIR;
    float y=d.y-elevation;
    float h=max(y,0.);
    float cloud=weather.x;
    float rain=smoothstep(.10,1.,weather.y);

    // 갠 하늘. 맑은 날의 하늘(art/d/looks/light/summer.gdshader)과 같은 네 단계다.
    vec3 open=mix(vec3(.915,.963,.988),vec3(.760,.905,.985),smoothstep(0.,.26,y));
    open=mix(open,vec3(.310,.630,.935),smoothstep(.19,.52,y));
    open=mix(open,vec3(.175,.480,.860),smoothstep(.52,1.05,y));
    // 구름이 얇은 자리도 푸르게 트이지 않고 뿌옇게 밝을 뿐이다.
    open=mix(open,vec3(.690,.748,.784),smoothstep(.40,.85,cloud));

    // 구름장. 머리 위로 갈수록 크고 능선으로 갈수록 납작하게 겹친다.
    vec2 deck=d.xz/(h+.19);
    // 구름장도 풀이 눕는 쪽(wind.gdshaderinc의 SW_WAY)으로 흐른다.
    vec2 blown=vec2(.0068,.0032)*TIME;
    float hand=.6*mark(deck*vec2(.050,.083)-.1*blown)+.4*mark(deck*vec2(.17,.21));
    float broad=bank(deck*vec2(.80,1.45)-blown);
    float torn=bank(deck*vec2(2.10,4.30)-1.7*blown+vec2(5.1,2.3));
    // 비구름의 바람을 따라 먹을 한 번 더 끌되, 비가 짙어도 맑은 구멍은 내지 않는다.
    // 천정을 축으로 도는 결이라, G–I를 오르며 바라보는 북쪽에서 구름장과 같은 동쪽으로 흐르게 돌린다.
    float twist=-.0025*TIME;
    vec3 sheet_dir=d;
    sheet_dir.xz=mat2(vec2(cos(twist),sin(twist)),vec2(-sin(twist),cos(twist)))*d.xz;
    vec3 grain=cloud_fibre(sheet_dir,atan(sheet_dir.x,-sheet_dir.z));
    float dry=dot(grain,vec3(.39,.46,.24));
    float thick=.60*broad+.40*torn+.045*hand+.088*dry;
    float brim=mix(.64,.12,smoothstep(.45,1.,cloud));
    float cover=smoothstep(brim,brim+.060,thick);

    // 네 겹으로 바른 먹. 겹마다 마른 가장자리가 남는다.
    float ink=clamp((thick-.33)/.34,0.,.999)*4.;
    float f=fract(ink);
    float wash=(floor(ink)+smoothstep(0.,.42,f))*.25-.050*smoothstep(.72,.93,f)*(1.-smoothstep(.93,1.,f));
    wash=mix(wash,ink*.25,.35);
    vec3 pale=mix(vec3(.700,.756,.790),vec3(.505,.570,.618),weather.w);
    vec3 belly=mix(vec3(.448,.530,.598),vec3(.255,.332,.400),weather.w);
    vec3 body=mix(pale,belly,clamp(wash,0.,1.)*mix(.86,1.,rain));
    // 비층운. 젖은 종이를 통째로 덮은 뒤 위쪽에 농묵을 쌓고, 밑으로 번진 구름 조각만 진하게 남긴다.
    float squall=smoothstep(.48,.96,weather.y);
    if(squall>0.){
        vec2 wet=deck*vec2(.115,.087)-.13*blown;
        float spread=mark(wet+.23);
        float fibre=mark(2.35*wet+.51+.012*spread);
        float range=smoothstep(.10,.74,h);
        float ink_mass=.69*broad+.31*torn+.048*spread+.014*fibre;
        float wash_edge=h+.105*spread+.058*fibre+.27*(broad-.5)+.095*d.z;
        float wet_wash=smoothstep(.11,.79,wash_edge);
        float top_wash=smoothstep(.33,.56,wash_edge+.10*dry);
        float bloom=smoothstep(.30,.72,ink_mass);
        vec3 ceiling=mix(vec3(.443,.531,.593),vec3(.123,.193,.279),.58*wet_wash+.42*top_wash);
        ceiling+=vec3(.098,.090,.079)*(.46-bloom)+vec3(.043,.047,.049)*(.70*spread+.30*fibre);
        // 낮은 구름 아래의 회백색과 먼 산 사이에 붓 끝이 갈라진 어두운 자락을 남긴다.
        float low=1.-smoothstep(.0,.24,abs(h-.255-.055*d.z-.045*spread));
        float fray=smoothstep(.46,.555,ink_mass+.047*dry);
        ceiling+=vec3(.082,.083,.073)*low*(1.-fray);
        ceiling-=vec3(.146,.159,.153)*low*fray;
        ceiling=mix(mon_low(),ceiling,smoothstep(.035,.26,h)*(.76+.24*range));
        body=mix(body,ceiling,squall);
        cover=mix(cover,1.,squall);
    }
    vec3 col=mix(open,body,cover);
    // 구름 끝에 남은 마른 종이
    float lip=cover*(1.-cover)*4.;
    col=mix(col,vec3(.830,.856,.868),.30*lip*(1.-rain));

    // 능선 위의 밝은 띠. 굵은 비는 구름 밑자락을 끌고 내려와 띠를 흐린다.
    float sheet=mon_noise(vec2(atan(d.x,-d.z)*9.+3.*h,1.6*h)+vec2(.012*TIME,0.));
    float band=1.-smoothstep(.015,mix(.150,.270,rain),h+.030*(broad-.5)+.05*rain*(sheet-.5));
    col=mix(col,mon_low(),band);
    // 물안개골의 흐린 해. 맑은 날과 같은 방위에 두고, 층층폭포로 이어지는 빗발에 잠기게 한다.
    float show_sun=1.-smoothstep(.0,.16,weather.y);
    if(show_sun>0.){
        vec3 sun=normalize(vec3(-.386,.502,.559));
        vec3 delta=d-sun;
        float r2=dot(delta,delta);
        // 한지 결을 따라 얇은 구름에만 미색이 배고, 진한 구름은 해 앞을 가로지른다.
        float veil=smoothstep(.31,.69,thick+.13*grain.y+.045*grain.z);
        float scatter=.56*exp(-11.*r2)+.32*exp(-57.*r2)+.12*exp(-172.*r2);
        float face=1.-smoothstep(.039,.060,sqrt(r2)+.002*grain.z+.006*veil);
        vec3 lit=mix(col,vec3(.997,.955,.842),scatter*(.69-.34*veil));
        lit=mix(lit,vec3(1.,.992,.910),face*(.90-.53*veil));
        col=mix(col,lit,show_sun);
    }
    COLOR=col+.004*hand+.032*dry*(1.-band)*(1.-squall);
}
